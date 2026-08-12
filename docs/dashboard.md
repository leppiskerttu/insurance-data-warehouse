# Metabase dashboard

Metabase is an optional downstream consumer of the `analytics` star schema. It does not replace the
SQL model or move transformations into a BI tool. The dashboard proves that the warehouse supports
an actual reporting workload while keeping this repository focused on data engineering.

```mermaid
flowchart LR
  RV["Raw Data Vault"] --> STAR["Analytics star schema"]
  STAR --> VIEWS["Stable reporting views"]
  VIEWS --> MB["Metabase dashboard"]
```

Run `docker compose up -d --wait`, `make pipeline`, and `make dashboard`, then open
<http://localhost:3000>. The local credentials come from `METABASE_ADMIN_EMAIL` and
`METABASE_ADMIN_PASSWORD` in `.env`; example values are deliberately non-production credentials.

The idempotent provisioning script creates:

- a connection whose Metabase schema-discovery filter includes only `analytics`;
- an `Insurance Portfolio` collection;
- an `Insurance Claims Overview` dashboard;
- KPI cards for total amount, claim count, and average processing time;
- monthly trend, policy-type, outcome, city, and high-value-customer visualizations.

Metabase application metadata lives in a separate PostgreSQL container and named volume. This keeps
questions and dashboards when containers restart. `docker compose down` preserves them;
`docker compose down -v` intentionally deletes both warehouse and Metabase volumes.

The schema-discovery filter keeps the local UI focused but is not a database security boundary.
This is local portfolio infrastructure. A production deployment would use TLS, secrets management,
SSO, backups, a dedicated read-only database role, and a supported upgrade process.
