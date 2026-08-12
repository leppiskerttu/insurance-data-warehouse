CREATE TABLE IF NOT EXISTS raw_vault.hub_customer (
    customer_hk char(64) PRIMARY KEY, customer_bk text NOT NULL UNIQUE,
    load_dts timestamptz NOT NULL, record_source text NOT NULL
);
CREATE TABLE IF NOT EXISTS raw_vault.hub_policy (
    policy_hk char(64) PRIMARY KEY, policy_bk text NOT NULL UNIQUE,
    load_dts timestamptz NOT NULL, record_source text NOT NULL
);
CREATE TABLE IF NOT EXISTS raw_vault.hub_claim (
    claim_hk char(64) PRIMARY KEY, claim_bk text NOT NULL UNIQUE,
    load_dts timestamptz NOT NULL, record_source text NOT NULL
);

CREATE TABLE IF NOT EXISTS raw_vault.link_customer_policy (
    customer_policy_hk char(64) PRIMARY KEY,
    customer_hk char(64) NOT NULL REFERENCES raw_vault.hub_customer(customer_hk),
    policy_hk char(64) NOT NULL REFERENCES raw_vault.hub_policy(policy_hk),
    load_dts timestamptz NOT NULL, record_source text NOT NULL,
    UNIQUE (customer_hk, policy_hk)
);
CREATE TABLE IF NOT EXISTS raw_vault.link_policy_claim (
    policy_claim_hk char(64) PRIMARY KEY,
    policy_hk char(64) NOT NULL REFERENCES raw_vault.hub_policy(policy_hk),
    claim_hk char(64) NOT NULL REFERENCES raw_vault.hub_claim(claim_hk),
    load_dts timestamptz NOT NULL, record_source text NOT NULL,
    UNIQUE (policy_hk, claim_hk)
);

CREATE TABLE IF NOT EXISTS raw_vault.sat_customer (
    customer_hk char(64) NOT NULL REFERENCES raw_vault.hub_customer(customer_hk),
    load_dts timestamptz NOT NULL, hashdiff char(64) NOT NULL,
    first_name text NOT NULL, last_name text NOT NULL, birth_date date NOT NULL,
    city text NOT NULL, postal_code text NOT NULL, email text NOT NULL,
    customer_since date NOT NULL, source_updated_at timestamptz NOT NULL,
    record_source text NOT NULL, PRIMARY KEY (customer_hk, load_dts)
);
CREATE TABLE IF NOT EXISTS raw_vault.sat_policy (
    policy_hk char(64) NOT NULL REFERENCES raw_vault.hub_policy(policy_hk),
    load_dts timestamptz NOT NULL, hashdiff char(64) NOT NULL,
    policy_type text NOT NULL, start_date date NOT NULL, end_date date NOT NULL,
    premium_amount numeric(12,2) NOT NULL, status text NOT NULL,
    source_updated_at timestamptz NOT NULL, record_source text NOT NULL,
    PRIMARY KEY (policy_hk, load_dts)
);
CREATE TABLE IF NOT EXISTS raw_vault.sat_claim (
    claim_hk char(64) NOT NULL REFERENCES raw_vault.hub_claim(claim_hk),
    load_dts timestamptz NOT NULL, hashdiff char(64) NOT NULL,
    claim_date date NOT NULL, claim_type text NOT NULL, claim_amount numeric(14,2) NOT NULL,
    status text NOT NULL, description text, source_updated_at timestamptz NOT NULL,
    record_source text NOT NULL, PRIMARY KEY (claim_hk, load_dts)
);

CREATE INDEX IF NOT EXISTS ix_sat_customer_latest ON raw_vault.sat_customer(customer_hk, load_dts DESC);
CREATE INDEX IF NOT EXISTS ix_sat_policy_latest ON raw_vault.sat_policy(policy_hk, load_dts DESC);
CREATE INDEX IF NOT EXISTS ix_sat_claim_latest ON raw_vault.sat_claim(claim_hk, load_dts DESC);
CREATE INDEX IF NOT EXISTS ix_link_cp_customer ON raw_vault.link_customer_policy(customer_hk);
CREATE INDEX IF NOT EXISTS ix_link_cp_policy ON raw_vault.link_customer_policy(policy_hk);
CREATE INDEX IF NOT EXISTS ix_link_pc_policy ON raw_vault.link_policy_claim(policy_hk);
CREATE INDEX IF NOT EXISTS ix_link_pc_claim ON raw_vault.link_policy_claim(claim_hk);
