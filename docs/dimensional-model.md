# Dimensional model

```mermaid
erDiagram
  DIM_CUSTOMER ||--o{ FACT_CLAIM : customer
  DIM_POLICY ||--o{ FACT_CLAIM : policy
  DIM_DATE ||--o{ FACT_CLAIM : occurred_on
```

`fact_claim` has one row per claim. Its additive measure is `claim_amount`; derived measures include
processing days and 0/1 outcome flags. Degenerate `claim_id` remains on the fact for traceability.

Customer and policy attributes can change and are useful historically, so both dimensions are SCD
Type 2. `valid_from`, `valid_to`, and `is_current` are calculated from satellite load timestamps.
Surrogate keys distinguish versions and decouple analytics from hash/business keys. The date
dimension makes calendar grouping explicit and reusable.

This version deliberately assigns facts to current dimension rows. For strict "as-known-then"
reporting, the next iteration would resolve the dimension key using an explicit business-effective
timestamp (`fact.event_ts >= dim.valid_from AND fact.event_ts < dim.valid_to`) and define a policy
for late-arriving versions.

