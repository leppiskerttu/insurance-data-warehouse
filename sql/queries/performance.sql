-- Run each section in psql. This intentionally demonstrates a selective predicate.
-- BEFORE: temporarily remove the targeted index, then retain the plan as evidence.
DROP INDEX IF EXISTS analytics.ix_fact_claim_status_amount;
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT claim_id, claim_amount FROM analytics.fact_claim
WHERE claim_status = 'Rejected' AND claim_amount >= 24000;

-- OPTIMIZATION: a partial covering index stays small and serves exactly this rare query.
CREATE INDEX ix_fact_claim_status_amount
ON analytics.fact_claim (claim_amount) INCLUDE (claim_id)
WHERE claim_status = 'Rejected';
ANALYZE analytics.fact_claim;

-- AFTER: PostgreSQL can use the partial index, often as an index-only scan.
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT claim_id, claim_amount FROM analytics.fact_claim
WHERE claim_status = 'Rejected' AND claim_amount >= 24000;

