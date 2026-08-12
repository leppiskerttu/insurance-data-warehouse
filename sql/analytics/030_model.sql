CREATE TABLE IF NOT EXISTS analytics.dim_date (
    date_key integer PRIMARY KEY, full_date date NOT NULL UNIQUE, year smallint NOT NULL,
    quarter smallint NOT NULL, month smallint NOT NULL, month_name text NOT NULL,
    day_of_month smallint NOT NULL, is_weekend boolean NOT NULL
);
CREATE TABLE IF NOT EXISTS analytics.dim_customer (
    customer_key bigint PRIMARY KEY, customer_hk char(64) NOT NULL,
    customer_id text NOT NULL, first_name text NOT NULL, last_name text NOT NULL,
    birth_date date NOT NULL, city text NOT NULL, postal_code text NOT NULL,
    customer_since date NOT NULL, valid_from timestamptz NOT NULL,
    valid_to timestamptz NOT NULL, is_current boolean NOT NULL,
    UNIQUE (customer_hk, valid_from)
);
CREATE TABLE IF NOT EXISTS analytics.dim_policy (
    policy_key bigint PRIMARY KEY, policy_hk char(64) NOT NULL,
    policy_id text NOT NULL, policy_type text NOT NULL, start_date date NOT NULL,
    end_date date NOT NULL, premium_amount numeric(12,2) NOT NULL, status text NOT NULL,
    valid_from timestamptz NOT NULL, valid_to timestamptz NOT NULL, is_current boolean NOT NULL,
    UNIQUE (policy_hk, valid_from)
);
CREATE TABLE IF NOT EXISTS analytics.fact_claim (
    claim_key bigint PRIMARY KEY, claim_id text NOT NULL UNIQUE,
    claim_hk char(64) NOT NULL, customer_key bigint NOT NULL REFERENCES analytics.dim_customer(customer_key),
    policy_key bigint NOT NULL REFERENCES analytics.dim_policy(policy_key),
    claim_date_key integer NOT NULL REFERENCES analytics.dim_date(date_key),
    claim_amount numeric(14,2) NOT NULL CHECK (claim_amount >= 0),
    processing_days integer NOT NULL CHECK (processing_days >= 0),
    approved_indicator smallint NOT NULL CHECK (approved_indicator IN (0,1)),
    rejected_indicator smallint NOT NULL CHECK (rejected_indicator IN (0,1)),
    claim_status text NOT NULL, claim_type text NOT NULL,
    warehouse_loaded_at timestamptz NOT NULL
);

TRUNCATE analytics.fact_claim, analytics.dim_customer, analytics.dim_policy, analytics.dim_date;

INSERT INTO analytics.dim_date
SELECT to_char(d, 'YYYYMMDD')::integer, d::date, extract(year from d)::smallint,
       extract(quarter from d)::smallint, extract(month from d)::smallint,
       trim(to_char(d, 'Month')), extract(day from d)::smallint,
       extract(isodow from d) IN (6,7)
FROM generate_series('2010-01-01'::date, '2030-12-31'::date, interval '1 day') d;

WITH versions AS (
    SELECT sc.*, hc.customer_bk,
           lead(sc.load_dts, 1, 'infinity'::timestamptz)
               OVER (PARTITION BY sc.customer_hk ORDER BY sc.load_dts) AS next_load,
           row_number() OVER (ORDER BY sc.customer_hk, sc.load_dts) AS sk
    FROM raw_vault.sat_customer sc JOIN raw_vault.hub_customer hc USING (customer_hk)
)
INSERT INTO analytics.dim_customer
SELECT sk, customer_hk, customer_bk, first_name, last_name, birth_date, city, postal_code,
       customer_since, load_dts, next_load, next_load = 'infinity'::timestamptz
FROM versions;

WITH versions AS (
    SELECT sp.*, hp.policy_bk,
           lead(sp.load_dts, 1, 'infinity'::timestamptz)
               OVER (PARTITION BY sp.policy_hk ORDER BY sp.load_dts) AS next_load,
           row_number() OVER (ORDER BY sp.policy_hk, sp.load_dts) AS sk
    FROM raw_vault.sat_policy sp JOIN raw_vault.hub_policy hp USING (policy_hk)
)
INSERT INTO analytics.dim_policy
SELECT sk, policy_hk, policy_bk, policy_type, start_date, end_date, premium_amount,
       status, load_dts, next_load, next_load = 'infinity'::timestamptz
FROM versions;

WITH latest_claim AS (
    SELECT DISTINCT ON (claim_hk) * FROM raw_vault.sat_claim
    ORDER BY claim_hk, load_dts DESC
), claim_rows AS (
    SELECT hc.claim_bk, hc.claim_hk, sc.claim_date, sc.claim_type, sc.claim_amount,
           sc.status, sc.source_updated_at, lpc.policy_hk, lcp.customer_hk
    FROM latest_claim sc
    JOIN raw_vault.hub_claim hc USING (claim_hk)
    JOIN raw_vault.link_policy_claim lpc USING (claim_hk)
    JOIN raw_vault.link_customer_policy lcp USING (policy_hk)
)
INSERT INTO analytics.fact_claim
SELECT row_number() OVER (ORDER BY cr.claim_hk), cr.claim_bk, cr.claim_hk,
       dc.customer_key, dp.policy_key, to_char(cr.claim_date, 'YYYYMMDD')::integer,
       cr.claim_amount,
       greatest(0, (cr.source_updated_at::date - cr.claim_date))::integer,
       (cr.status IN ('Approved', 'Paid'))::integer::smallint,
       (cr.status = 'Rejected')::integer::smallint,
       cr.status, cr.claim_type, statement_timestamp()
FROM claim_rows cr
JOIN analytics.dim_customer dc ON dc.customer_hk=cr.customer_hk AND dc.is_current
JOIN analytics.dim_policy dp ON dp.policy_hk=cr.policy_hk AND dp.is_current;

-- Star-schema access paths: grouping/filtering dimensions first, then fact joins.
CREATE INDEX IF NOT EXISTS ix_fact_claim_date ON analytics.fact_claim(claim_date_key);
CREATE INDEX IF NOT EXISTS ix_fact_claim_policy ON analytics.fact_claim(policy_key);
CREATE INDEX IF NOT EXISTS ix_fact_claim_customer ON analytics.fact_claim(customer_key);
CREATE INDEX IF NOT EXISTS ix_dim_customer_city_current ON analytics.dim_customer(city) WHERE is_current;
CREATE INDEX IF NOT EXISTS ix_dim_policy_type_current ON analytics.dim_policy(policy_type) WHERE is_current;
ANALYZE analytics.fact_claim;

CREATE OR REPLACE VIEW analytics.vw_claim_monthly AS
SELECT d.year, d.month, d.month_name,
       make_date(d.year, d.month, 1) AS month_start,
       count(*) AS claim_count, sum(f.claim_amount) AS total_claim_amount
FROM analytics.fact_claim f
JOIN analytics.dim_date d ON d.date_key = f.claim_date_key
GROUP BY d.year, d.month, d.month_name;

CREATE OR REPLACE VIEW analytics.vw_policy_type_summary AS
SELECT p.policy_type, count(*) AS claim_count,
       round(avg(f.claim_amount), 2) AS average_claim_amount,
       sum(f.claim_amount) AS total_claim_amount
FROM analytics.fact_claim f
JOIN analytics.dim_policy p ON p.policy_key = f.policy_key
GROUP BY p.policy_type;

CREATE OR REPLACE VIEW analytics.vw_city_claim_summary AS
SELECT c.city, count(*) AS claim_count,
       round(avg(f.claim_amount), 2) AS average_claim_amount,
       sum(f.claim_amount) AS total_claim_amount
FROM analytics.fact_claim f
JOIN analytics.dim_customer c ON c.customer_key = f.customer_key
GROUP BY c.city;

CREATE OR REPLACE VIEW analytics.vw_claim_outcomes AS
SELECT CASE
         WHEN approved_indicator = 1 THEN 'Approved or Paid'
         WHEN rejected_indicator = 1 THEN 'Rejected'
         ELSE 'Open or Processing'
       END AS outcome,
       count(*) AS claim_count, sum(claim_amount) AS total_claim_amount
FROM analytics.fact_claim
GROUP BY 1;

CREATE OR REPLACE VIEW analytics.vw_high_value_customers AS
SELECT c.customer_id, c.city, count(*) AS claim_count,
       sum(f.claim_amount) AS total_claim_amount
FROM analytics.fact_claim f
JOIN analytics.dim_customer c ON c.customer_key = f.customer_key
GROUP BY c.customer_id, c.city
ORDER BY total_claim_amount DESC
LIMIT 25;
