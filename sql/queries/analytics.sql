-- Total claim amount by calendar year.
SELECT d.year, count(*) AS claim_count, sum(f.claim_amount) AS total_claim_amount
FROM analytics.fact_claim f JOIN analytics.dim_date d ON d.date_key=f.claim_date_key
GROUP BY d.year ORDER BY d.year;

-- Claims and average amount by insurance type.
SELECT p.policy_type, count(*) AS claims, round(avg(f.claim_amount), 2) AS average_claim_amount
FROM analytics.fact_claim f JOIN analytics.dim_policy p ON p.policy_key=f.policy_key
GROUP BY p.policy_type ORDER BY average_claim_amount DESC;

-- Customer cities with the largest total losses.
SELECT c.city, count(*) AS claims, sum(f.claim_amount) AS total_claim_amount
FROM analytics.fact_claim f JOIN analytics.dim_customer c ON c.customer_key=f.customer_key
GROUP BY c.city ORDER BY total_claim_amount DESC;

-- Approved/Paid versus rejected claim outcomes.
SELECT sum(approved_indicator) AS approved_or_paid, sum(rejected_indicator) AS rejected,
       count(*) - sum(approved_indicator) - sum(rejected_indicator) AS pending
FROM analytics.fact_claim;

-- Customers whose total is over three times the population average.
WITH customer_totals AS (
  SELECT customer_key, sum(claim_amount) AS total FROM analytics.fact_claim GROUP BY customer_key
), threshold AS (SELECT avg(total) * 3 AS value FROM customer_totals)
SELECT c.customer_id, c.city, ct.total
FROM customer_totals ct JOIN threshold t ON ct.total > t.value
JOIN analytics.dim_customer c ON c.customer_key=ct.customer_key
ORDER BY ct.total DESC LIMIT 25;

