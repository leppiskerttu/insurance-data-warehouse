-- A single transaction timestamp makes each batch internally consistent.
INSERT INTO raw_vault.hub_customer
SELECT encode(digest(customer_id, 'sha256'), 'hex'), customer_id, statement_timestamp(), record_source
FROM staging.customer ON CONFLICT DO NOTHING;
INSERT INTO raw_vault.hub_policy
SELECT encode(digest(policy_id, 'sha256'), 'hex'), policy_id, statement_timestamp(), record_source
FROM staging.policy ON CONFLICT DO NOTHING;
INSERT INTO raw_vault.hub_claim
SELECT encode(digest(claim_id, 'sha256'), 'hex'), claim_id, statement_timestamp(), record_source
FROM staging.claim ON CONFLICT DO NOTHING;

INSERT INTO raw_vault.link_customer_policy
SELECT encode(digest(customer_id || '|' || policy_id, 'sha256'), 'hex'),
       encode(digest(customer_id, 'sha256'), 'hex'), encode(digest(policy_id, 'sha256'), 'hex'),
       statement_timestamp(), record_source
FROM staging.policy ON CONFLICT DO NOTHING;
INSERT INTO raw_vault.link_policy_claim
SELECT encode(digest(policy_id || '|' || claim_id, 'sha256'), 'hex'),
       encode(digest(policy_id, 'sha256'), 'hex'), encode(digest(claim_id, 'sha256'), 'hex'),
       statement_timestamp(), record_source
FROM staging.claim ON CONFLICT DO NOTHING;

WITH latest AS (
    SELECT DISTINCT ON (customer_hk) customer_hk, hashdiff
    FROM raw_vault.sat_customer ORDER BY customer_hk, load_dts DESC
), prepared AS (
    SELECT encode(digest(customer_id, 'sha256'), 'hex') AS hk,
           encode(digest(concat_ws('|', first_name, last_name, birth_date, city, postal_code,
                                   email, customer_since), 'sha256'), 'hex') AS hd, s.*
    FROM staging.customer s
)
INSERT INTO raw_vault.sat_customer
SELECT hk, statement_timestamp(), hd, first_name, last_name, birth_date, city, postal_code,
       email, customer_since, updated_at, record_source
FROM prepared p LEFT JOIN latest l ON l.customer_hk = p.hk
WHERE l.hashdiff IS DISTINCT FROM p.hd;

WITH latest AS (
    SELECT DISTINCT ON (policy_hk) policy_hk, hashdiff
    FROM raw_vault.sat_policy ORDER BY policy_hk, load_dts DESC
), prepared AS (
    SELECT encode(digest(policy_id, 'sha256'), 'hex') AS hk,
           encode(digest(concat_ws('|', policy_type, start_date, end_date, premium_amount,
                                   status), 'sha256'), 'hex') AS hd, s.*
    FROM staging.policy s
)
INSERT INTO raw_vault.sat_policy
SELECT hk, statement_timestamp(), hd, policy_type, start_date, end_date, premium_amount,
       status, updated_at, record_source
FROM prepared p LEFT JOIN latest l ON l.policy_hk = p.hk
WHERE l.hashdiff IS DISTINCT FROM p.hd;

WITH latest AS (
    SELECT DISTINCT ON (claim_hk) claim_hk, hashdiff
    FROM raw_vault.sat_claim ORDER BY claim_hk, load_dts DESC
), prepared AS (
    SELECT encode(digest(claim_id, 'sha256'), 'hex') AS hk,
           encode(digest(concat_ws('|', claim_date, claim_type, claim_amount, status,
                                   description), 'sha256'), 'hex') AS hd, s.*
    FROM staging.claim s
)
INSERT INTO raw_vault.sat_claim
SELECT hk, statement_timestamp(), hd, claim_date, claim_type, claim_amount, status,
       description, updated_at, record_source
FROM prepared p LEFT JOIN latest l ON l.claim_hk = p.hk
WHERE l.hashdiff IS DISTINCT FROM p.hd;
