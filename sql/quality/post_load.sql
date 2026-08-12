SELECT 'hub_customer_count_mismatch' AS check_name,
       abs((SELECT count(*) FROM raw_vault.hub_customer) - (SELECT count(*) FROM staging.customer)) AS failures
UNION ALL SELECT 'hub_policy_count_mismatch', abs((SELECT count(*) FROM raw_vault.hub_policy) - (SELECT count(*) FROM staging.policy))
UNION ALL SELECT 'hub_claim_count_mismatch', abs((SELECT count(*) FROM raw_vault.hub_claim) - (SELECT count(*) FROM staging.claim))
UNION ALL SELECT 'duplicate_current_customers', count(*) FROM (
    SELECT customer_hk FROM analytics.dim_customer WHERE is_current GROUP BY customer_hk HAVING count(*) > 1) x
UNION ALL SELECT 'duplicate_fact_claims', count(*) FROM (
    SELECT claim_id FROM analytics.fact_claim GROUP BY claim_id HAVING count(*) > 1) x
UNION ALL SELECT 'fact_claim_count_mismatch', abs((SELECT count(*) FROM analytics.fact_claim) - (SELECT count(*) FROM staging.claim));

