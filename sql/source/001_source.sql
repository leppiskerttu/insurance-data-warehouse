CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE SCHEMA IF NOT EXISTS source;
CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS raw_vault;
CREATE SCHEMA IF NOT EXISTS analytics;

CREATE TABLE IF NOT EXISTS source.customer (
    customer_id text PRIMARY KEY,
    first_name text NOT NULL,
    last_name text NOT NULL,
    birth_date date NOT NULL,
    city text NOT NULL,
    postal_code text NOT NULL,
    email text NOT NULL,
    customer_since date NOT NULL,
    updated_at timestamptz NOT NULL
);
CREATE TABLE IF NOT EXISTS source.policy (
    policy_id text PRIMARY KEY,
    customer_id text NOT NULL,
    policy_type text NOT NULL,
    start_date date NOT NULL,
    end_date date NOT NULL,
    premium_amount numeric(12,2) NOT NULL,
    status text NOT NULL,
    updated_at timestamptz NOT NULL
);
CREATE TABLE IF NOT EXISTS source.claim (
    claim_id text PRIMARY KEY,
    policy_id text NOT NULL,
    claim_date date NOT NULL,
    claim_type text NOT NULL,
    claim_amount numeric(14,2) NOT NULL,
    status text NOT NULL,
    description text,
    updated_at timestamptz NOT NULL
);

