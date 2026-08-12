CREATE UNLOGGED TABLE IF NOT EXISTS staging.customer (
    customer_id text PRIMARY KEY, first_name text NOT NULL, last_name text NOT NULL,
    birth_date date NOT NULL, city text NOT NULL, postal_code text NOT NULL,
    email text NOT NULL, customer_since date NOT NULL, updated_at timestamptz NOT NULL,
    record_source text NOT NULL DEFAULT 'synthetic_customer_csv'
);
CREATE UNLOGGED TABLE IF NOT EXISTS staging.policy (
    policy_id text PRIMARY KEY, customer_id text NOT NULL, policy_type text NOT NULL,
    start_date date NOT NULL, end_date date NOT NULL, premium_amount numeric(12,2) NOT NULL,
    status text NOT NULL, updated_at timestamptz NOT NULL,
    record_source text NOT NULL DEFAULT 'synthetic_policy_csv'
);
CREATE UNLOGGED TABLE IF NOT EXISTS staging.claim (
    claim_id text PRIMARY KEY, policy_id text NOT NULL, claim_date date NOT NULL,
    claim_type text NOT NULL, claim_amount numeric(14,2) NOT NULL, status text NOT NULL,
    description text, updated_at timestamptz NOT NULL,
    record_source text NOT NULL DEFAULT 'synthetic_claim_csv'
);

TRUNCATE staging.claim, staging.policy, staging.customer;
INSERT INTO staging.customer
SELECT trim(customer_id), initcap(trim(first_name)), initcap(trim(last_name)), birth_date,
       initcap(trim(city)), trim(postal_code), lower(trim(email)), customer_since, updated_at,
       'synthetic_customer_csv'
FROM source.customer;
INSERT INTO staging.policy
SELECT trim(policy_id), trim(customer_id), initcap(trim(policy_type)), start_date, end_date,
       premium_amount, initcap(trim(status)), updated_at, 'synthetic_policy_csv'
FROM source.policy;
INSERT INTO staging.claim
SELECT trim(claim_id), trim(policy_id), claim_date, initcap(trim(claim_type)), claim_amount,
       initcap(trim(status)), nullif(trim(description), ''), updated_at, 'synthetic_claim_csv'
FROM source.claim;

