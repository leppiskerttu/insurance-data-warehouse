# Raw Data Vault 2.0 model

```mermaid
erDiagram
  HUB_CUSTOMER ||--o{ SAT_CUSTOMER : describes
  HUB_CUSTOMER ||--o{ LINK_CUSTOMER_POLICY : participates
  HUB_POLICY ||--o{ SAT_POLICY : describes
  HUB_POLICY ||--o{ LINK_CUSTOMER_POLICY : participates
  HUB_POLICY ||--o{ LINK_POLICY_CLAIM : participates
  HUB_CLAIM ||--o{ SAT_CLAIM : describes
  HUB_CLAIM ||--o{ LINK_POLICY_CLAIM : participates
```

Hubs store the stable business key once. Links record first-seen relationships independently of
descriptive context. Satellites store context and change history. Each row records its load time and
source, while a SHA-256 hashdiff over canonical, ordered descriptive attributes cheaply detects
changes. Keys use SHA-256 rather than PostgreSQL `hashtext`, because SHA-256 is deterministic across
systems and has negligible collision risk for this scope.

Foreign keys are retained here to make this single-node teaching implementation self-validating.
Some high-throughput vault platforms omit them and validate asynchronously; that tradeoff is not
valuable at this scale. Satellites are insert-only. End dates are derived with `lead(load_dts)` so
updates never mutate raw history.

Links are indexed in both relationship directions because downstream claim resolution traverses
claim-to-policy and policy-to-customer. Latest-row satellite indexes match the partition key plus
descending load timestamp used by hashdiff comparison and point-in-time queries.

The loader compares the incoming hashdiff with the latest satellite row. An unchanged snapshot adds
nothing. A changed city or premium creates a new timestamped row and preserves the old row.
