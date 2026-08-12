SELECT 'null_customer_business_key' AS check_name, count(*) AS failures FROM staging.customer WHERE customer_id IS NULL OR customer_id = ''
UNION ALL SELECT 'null_policy_business_key', count(*) FROM staging.policy WHERE policy_id IS NULL OR policy_id = ''
UNION ALL SELECT 'null_claim_business_key', count(*) FROM staging.claim WHERE claim_id IS NULL OR claim_id = ''
UNION ALL SELECT 'duplicate_customer_business_key', count(*) FROM (SELECT customer_id FROM staging.customer GROUP BY customer_id HAVING count(*) > 1) x
UNION ALL SELECT 'duplicate_policy_business_key', count(*) FROM (SELECT policy_id FROM staging.policy GROUP BY policy_id HAVING count(*) > 1) x
UNION ALL SELECT 'duplicate_claim_business_key', count(*) FROM (SELECT claim_id FROM staging.claim GROUP BY claim_id HAVING count(*) > 1) x
UNION ALL SELECT 'orphan_policy_customer', count(*) FROM staging.policy p LEFT JOIN staging.customer c USING (customer_id) WHERE c.customer_id IS NULL
UNION ALL SELECT 'orphan_claim_policy', count(*) FROM staging.claim c LEFT JOIN staging.policy p USING (policy_id) WHERE p.policy_id IS NULL
UNION ALL SELECT 'invalid_policy_dates', count(*) FROM staging.policy WHERE end_date < start_date
UNION ALL SELECT 'negative_premium', count(*) FROM staging.policy WHERE premium_amount < 0
UNION ALL SELECT 'negative_claim_amount', count(*) FROM staging.claim WHERE claim_amount < 0
UNION ALL SELECT 'unexpected_policy_status', count(*) FROM staging.policy WHERE status NOT IN ('Active','Expired','Cancelled')
UNION ALL SELECT 'unexpected_claim_status', count(*) FROM staging.claim WHERE status NOT IN ('Open','Processing','Approved','Rejected','Paid');
