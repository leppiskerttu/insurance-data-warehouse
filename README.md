# Insurance Data Warehouse

![PostgreSQL 16](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql&logoColor=white)
![Python 3.11+](https://img.shields.io/badge/Python-3.11%2B-3776AB?logo=python&logoColor=white)
![Data Vault 2.0](https://img.shields.io/badge/Model-Data%20Vault%202.0-6A5ACD)
![Docker Compose](https://img.shields.io/badge/Runtime-Docker%20Compose-2496ED?logo=docker&logoColor=white)
![Tests](https://img.shields.io/badge/tests-5%20passing-2EA44F)

A portfolio-quality data engineering project for a fictional Finnish insurance company. It builds
a complete, reproducible path from synthetic operational data to a historized Data Vault 2.0
warehouse, an analytics-ready star schema, and a provisioned Metabase dashboard.

The project is intentionally focused on the work expected from a Data Engineer: SQL, PostgreSQL,
data modeling, historization, data quality, orchestration, query optimization, automated testing,
Docker, and CI/CD. Python coordinates the workflow, while the important transformations remain
visible as reviewable SQL.

> **Synthetic data only.** Every customer, identifier, email address, policy, and claim is generated.
> Email addresses use the non-routable `.invalid` domain. No real personal or insurance data is used.

## Contents

- [Business scenario](#business-scenario)
- [What this project demonstrates](#what-this-project-demonstrates)
- [Architecture](#architecture)
- [Data volumes](#data-volumes)
- [Data Vault 2.0 model](#data-vault-20-model)
- [Dimensional model](#dimensional-model)
- [Pipeline behavior](#pipeline-behavior)
- [Data quality](#data-quality)
- [Analytics dashboard](#analytics-dashboard)
- [Performance optimization](#performance-optimization)
- [Local setup on macOS](#local-setup-on-macos)
- [Testing](#testing)
- [Azure DevOps CI](#azure-devops-ci)
- [Repository structure](#repository-structure)
- [Design decisions and limitations](#design-decisions-and-limitations)
- [Interview discussion guide](#interview-discussion-guide)

## Business scenario

The fictional insurer receives snapshot data from three operational domains:

| Domain | Example content | Business relationship |
|---|---|---|
| Customers | identity, birth date, city, postal code, customer start date | one customer can own multiple policies |
| Policies | product type, coverage dates, premium, status | one policy belongs to a customer and can have multiple claims |
| Claims | event date, amount, status, description | one claim belongs to a policy |

The warehouse must preserve changes instead of overwriting them, validate referential and business
rules before integration, and expose a simple reporting model for claim analysis.

Example questions answered by the analytics layer include:

- How much has the insurer paid or reserved by year and month?
- Which policy categories generate the highest total and average claim amounts?
- How do approved, rejected, and pending outcomes compare?
- Which cities and customers have the largest cumulative claim totals?
- How long does claim processing take on average?

## What this project demonstrates

| Capability | Evidence in this repository |
|---|---|
| SQL | Set-based transformations, CTEs, window functions, joins, aggregations, point-in-time queries, and execution plans |
| PostgreSQL | `COPY`, schemas, extensions, constraints, transactions, partial/covering indexes, `ANALYZE`, and `EXPLAIN ANALYZE` |
| Relational design | Primary and foreign keys, unique constraints, checks, deliberate data types, and explicit table grain |
| Data Vault 2.0 | Hash-keyed Hubs and Links, append-only Satellites, hashdiff change detection, load timestamps, and record source |
| Dimensional modeling | Claim fact table, surrogate keys, conformed date dimension, and SCD Type 2 customer/policy dimensions |
| ETL/ELT | Deterministic source generation, staging standardization, SQL-based warehouse loading, and Python orchestration |
| Historical data | Immutable Satellite versions and window-based validity ranges |
| Data quality | 13 pre-load checks, 6 post-load reconciliations, database constraints, and fail-fast execution |
| Performance | Access-path-driven indexes and a measured before/after PostgreSQL plan comparison |
| Testing | Unit tests, opt-in database integration tests, Ruff linting, and formatting validation |
| CI/CD | Azure DevOps pipeline with PostgreSQL initialization, warehouse build, quality gates, and tests |
| Analytics delivery | Stable reporting views and an idempotently provisioned Metabase dashboard |

## Architecture

```mermaid
flowchart LR
    GEN["Deterministic synthetic generator"] --> CSV["CSV source snapshots"]
    CSV --> SRC["source schema"]
    SRC --> STG["staging schema"]
    STG --> PRE{"13 critical quality checks"}
    PRE -->|Pass| RV["raw_vault schema"]
    PRE -->|Fail| STOP["Rollback batch"]
    RV --> STAR["analytics star schema"]
    STAR --> POST{"6 reconciliation checks"}
    POST -->|Pass| SQL["Analytics SQL"]
    POST -->|Pass| BI["Metabase dashboard"]
    POST -->|Fail| STOP
```

| Layer | Responsibility | Load behavior |
|---|---|---|
| Generated source | Reproducible fictional customer, policy, and claim snapshots | Recreated from a fixed seed |
| `source` | PostgreSQL landing area that mirrors source-system columns | Snapshot replacement |
| `staging` | Standardization and the batch validation boundary | Truncate and reload |
| `raw_vault` | Auditable keys, relationships, provenance, and descriptive history | Insert-only and change-aware |
| `analytics` | Business-friendly dimensional model and reporting views | Rebuilt reproducibly from the Vault |
| Metabase | Downstream BI consumer of the analytics layer | Idempotently provisioned through the API |

The warehouse portion runs in one database transaction. A critical check or SQL error raises an
exception and rolls the batch back. The orchestration is intentionally lightweight: Python owns
sequencing and failure propagation; SQL owns data transformation.

More detail: [architecture decisions](docs/architecture.md).

## Data volumes

The default local dataset is large enough to make query plans and indexes meaningful while remaining
comfortable on a normal development laptop.

| Entity | Default rows |
|---|---:|
| Customers | 20,000 |
| Policies | 50,000 |
| Claims | 150,000 |
| Total source rows | 220,000 |

The generator uses `DATA_SEED`, so the same configuration produces the same relationships and
measure values. Volumes can be overridden through environment variables without changing code.

## Data Vault 2.0 model

```mermaid
erDiagram
    HUB_CUSTOMER ||--o{ SAT_CUSTOMER : "described by"
    HUB_CUSTOMER ||--o{ LINK_CUSTOMER_POLICY : participates
    HUB_POLICY ||--o{ SAT_POLICY : "described by"
    HUB_POLICY ||--o{ LINK_CUSTOMER_POLICY : participates
    HUB_POLICY ||--o{ LINK_POLICY_CLAIM : participates
    HUB_CLAIM ||--o{ SAT_CLAIM : "described by"
    HUB_CLAIM ||--o{ LINK_POLICY_CLAIM : participates
```

### Hubs

`hub_customer`, `hub_policy`, and `hub_claim` store one stable business key per business entity.
Their SHA-256 hash keys are deterministic and independent of database-generated sequences.

### Links

`link_customer_policy` and `link_policy_claim` store first-seen business relationships. Link hash
keys are generated from the ordered participating business keys. Relationship columns are indexed
in both traversal directions because analytics resolves claim → policy → customer.

### Satellites

`sat_customer`, `sat_policy`, and `sat_claim` hold descriptive context. Every row includes:

- the parent Hub hash key;
- warehouse load timestamp;
- record source;
- source update timestamp;
- SHA-256 hashdiff over ordered descriptive attributes.

The loader compares each incoming hashdiff with the latest version for that Hub. An unchanged
snapshot inserts nothing. A changed city, policy status, premium, or claim attribute creates a new
Satellite row while retaining the previous version.

```sql
SELECT h.customer_bk,
       s.city,
       s.load_dts AS valid_from,
       lead(s.load_dts, 1, 'infinity'::timestamptz)
         OVER (PARTITION BY s.customer_hk ORDER BY s.load_dts) AS valid_to
FROM raw_vault.hub_customer h
JOIN raw_vault.sat_customer s USING (customer_hk)
WHERE h.customer_bk = 'C0000001'
ORDER BY s.load_dts;
```

See [Data Vault design](docs/data-vault.md) and the complete
[historical queries](sql/queries/history.sql).

## Dimensional model

```mermaid
erDiagram
    DIM_CUSTOMER ||--o{ FACT_CLAIM : customer
    DIM_POLICY ||--o{ FACT_CLAIM : policy
    DIM_DATE ||--o{ FACT_CLAIM : "claim date"
```

**`fact_claim` grain: one row per insurance claim in the latest Raw Vault snapshot.**

| Object | Modeling choice |
|---|---|
| `fact_claim` | Claim amount, processing duration, outcome indicators, status, type, and degenerate claim ID |
| `dim_customer` | SCD Type 2 history for customer attributes and geography |
| `dim_policy` | SCD Type 2 history for policy attributes, premium, and status |
| `dim_date` | Reusable calendar attributes from 2010 through 2030 |
| Reporting views | Stable interfaces for month, policy type, city, outcome, and customer reporting |

Surrogate keys distinguish dimension versions and decouple reporting joins from source identifiers
and Data Vault hashes. `valid_from`, `valid_to`, and `is_current` are derived from Satellite load
timestamps with window functions.

See [dimensional model decisions](docs/dimensional-model.md).

## Pipeline behavior

Run the complete workflow with `make pipeline` or `python -m pipeline.run`:

```text
1/5 Generate deterministic source snapshots
2/5 COPY source rows and standardize staging data
3/5 Execute pre-Vault quality gates
4/5 load Hubs, Links, and changed Satellite versions
5/5 Build analytics and execute reconciliation checks
```

Important operational properties:

- **Transactional:** failures roll back the database batch.
- **Idempotent integration:** unchanged reruns do not duplicate Hubs, Links, or Satellites.
- **Deterministic input:** seed and row counts make defects reproducible.
- **Visible transformations:** domain logic remains in version-controlled SQL.
- **Set based:** hashdiff comparison uses latest-version joins instead of row-by-row lookups.
- **Traceable:** load timestamps and record sources are present throughout the Raw Vault.

The verified default-volume run completed successfully in approximately 13 seconds after Docker
images and containers were warm. Runtime varies by hardware and Docker resource allocation.

## Data quality

Critical validation is executable SQL, not documentation-only expectations.

### Before Raw Vault loading

The pipeline fails on:

- null or empty customer, policy, and claim business keys;
- duplicate customer, policy, and claim business keys;
- policies referencing missing customers;
- claims referencing missing policies;
- policy end dates before start dates;
- negative premium or claim amounts;
- unexpected policy and claim statuses.

### After dimensional loading

The pipeline reconciles:

- Staging-to-Hub customer, policy, and claim counts;
- exactly one current customer dimension member per business key;
- uniqueness of claims at the fact grain;
- Staging-to-fact claim counts.

PostgreSQL primary keys, foreign keys, `NOT NULL`, `UNIQUE`, and `CHECK` constraints provide an
additional defensive layer. A failed critical check raises `DataQualityError` and prevents commit.

## Analytics dashboard

Metabase is included as a downstream consumer, not as a place to hide transformations. The Docker
environment runs Metabase with a separate PostgreSQL application database so dashboard metadata
survives container restarts.

`make dashboard` provisions the following assets through the Metabase REST API:

- Insurance Portfolio collection;
- Insurance Claims Overview dashboard;
- total claim amount KPI;
- claim count KPI;
- average processing duration KPI;
- monthly claim amount trend;
- policy type comparison;
- claim outcome distribution;
- city comparison;
- top 25 highest-value customers.

Open <http://localhost:3000> after setup. Credentials are read from the ignored local `.env` file.
Re-running `make dashboard` is safe and does not duplicate the collection, dashboard, or cards.

See [dashboard implementation](docs/dashboard.md).

## Performance optimization

The repository includes a reproducible PostgreSQL experiment for rejected claims valued at least
EUR 24,000. The initial query has no specialized access path. The optimized version adds a selective
partial covering index:

```sql
CREATE INDEX ix_fact_claim_status_amount
ON analytics.fact_claim (claim_amount) INCLUDE (claim_id)
WHERE claim_status = 'Rejected';
```

Verified locally with 150,000 fact rows on PostgreSQL 16:

| Metric | Before | After | Improvement |
|---|---:|---:|---:|
| Plan | Parallel sequential scan | Bitmap index + heap scan | Selective access path |
| Returned rows | 582 | 582 | Same result |
| Fact heap buffers | 3,326 | 534 | ~84% fewer |
| Execution time | 15.659 ms | 0.719 ms | ~21.8× faster |

The key evidence is reduced buffer work and a changed scan strategy; exact timings depend on cache,
hardware, PostgreSQL version, and row volume.

Run the experiment yourself:

```bash
mkdir -p data/performance
docker compose exec -T postgres psql -U insurance -d insurance_dw \
  < sql/queries/performance.sql | tee data/performance/explain.txt
```

See the [performance walkthrough](docs/performance.md).

## Local setup on macOS

### Prerequisites

- Git
- Docker Desktop
- Python 3.11 or newer
- GNU Make, included with Xcode Command Line Tools

Optional Homebrew setup:

```bash
brew install git python
brew install --cask docker
```

Start Docker Desktop before continuing.

### Install and run

```bash
git clone <your-repository-url>
cd insurance-data-warehouse

cp .env.example .env
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

docker compose up -d --wait
make pipeline
make dashboard
RUN_INTEGRATION=1 make test
```

If port 5432 is already occupied by a local PostgreSQL installation, set this in `.env` before
starting the containers:

```dotenv
POSTGRES_PORT=5433
```

### Inspect the warehouse

```bash
docker compose exec postgres psql -U insurance -d insurance_dw
```

Useful commands inside `psql`:

```text
\dn
\dt raw_vault.*
\dt analytics.*
\dv analytics.*
```

Example query:

```sql
SELECT policy_type,
       claim_count,
       average_claim_amount,
       total_claim_amount
FROM analytics.vw_policy_type_summary
ORDER BY total_claim_amount DESC;
```

### Common commands

| Command | Purpose |
|---|---|
| `make db-up` | Start PostgreSQL and Metabase containers and wait for health checks |
| `make pipeline` | Generate data and rebuild the complete warehouse |
| `make dashboard` | Idempotently provision Metabase assets |
| `make quality` | Run post-load reconciliation checks |
| `make analytics` | Print a representative analytics result |
| `make history-demo` | Create and display a second customer history version |
| `make test` | Run tests; database tests require `RUN_INTEGRATION=1` |
| `make lint` | Validate Ruff linting and formatting |
| `make db-down` | Stop containers without deleting persisted volumes |

To intentionally remove all local database and Metabase state:

```bash
docker compose down -v
```

## Testing

Run fast tests without a database:

```bash
make test
```

Run the complete suite after `make pipeline`:

```bash
RUN_INTEGRATION=1 make test
```

Current verified result:

```text
5 passed
```

The tests cover:

- generator row counts and source relationships;
- non-negative generated claim amounts;
- successful and failing quality-gate behavior;
- count reconciliation across Staging, Raw Vault, and analytics;
- absence of orphan fact dimension references;
- prevention of consecutive duplicate Satellite versions.

Lint and formatting checks:

```bash
make lint
```

## Azure DevOps CI

[`azure-pipelines.yml`](azure-pipelines.yml) demonstrates a focused CI workflow on a Microsoft-hosted
Ubuntu agent:

1. select Python 3.11;
2. install pinned dependencies;
3. initialize PostgreSQL;
4. validate Python linting and formatting;
5. validate the Docker Compose definition;
6. generate a smaller CI dataset;
7. build all warehouse layers;
8. execute SQL quality gates;
9. run unit and database integration tests.

CI uses 1,000 customers, 2,500 policies, and 7,500 claims to control build time while executing the
same transformations and constraints as the default local workload. Passwords and connection
details are supplied as environment variables; `.env` is intentionally excluded from Git.

## Repository structure

```text
insurance-data-warehouse/
├── README.md
├── Makefile
├── docker-compose.yml
├── azure-pipelines.yml
├── .env.example
├── docs/
│   ├── architecture.md
│   ├── dashboard.md
│   ├── data-vault.md
│   ├── dimensional-model.md
│   └── performance.md
├── pipeline/
│   ├── generate_data.py
│   ├── load_staging.py
│   ├── load_raw_vault.py
│   ├── load_analytics.py
│   ├── quality.py
│   ├── setup_metabase.py
│   └── run.py
├── sql/
│   ├── source/
│   ├── staging/
│   ├── raw_vault/
│   ├── analytics/
│   ├── quality/
│   └── queries/
├── tests/
├── data/generated/
└── data/performance/
```

## Design decisions and limitations

This is a deliberately scoped portfolio warehouse, not a production insurance platform.

| Decision | Reason | Production evolution |
|---|---|---|
| Deterministic CSV snapshots | Reproducible and easy to inspect | Object storage, source APIs, CDC, and immutable landing zones |
| Lightweight Python orchestration | Keeps SQL visible and avoids framework overhead | Airflow, Dagster, Azure Data Factory, or another scheduler |
| SHA-256 keys and hashdiffs | Deterministic across systems with negligible collision risk at this scale | Central canonicalization standards and collision monitoring |
| Raw Vault foreign keys | Self-validating single-node teaching implementation | Platform-dependent asynchronous validation at high throughput |
| Rebuilt analytics model | Simple, deterministic, and transparent | Incremental dimension/fact merges and late-arriving-data handling |
| Facts join current dimension members | Supports current-state portfolio reporting | Business-effective timestamps and strict as-was dimension resolution |
| Metabase schema filter | Keeps the local UI focused | Dedicated read-only database role, SSO, TLS, and governed permissions |
| Local Docker volumes | Easy developer setup | Managed databases, backups, restore tests, monitoring, and secrets vaults |

Intentionally excluded: a custom frontend, microservices, Kubernetes, real personal data, real-time
streaming, production authentication, multi-active Satellites, PIT/Bridge tables, and enterprise
observability. These omissions keep the project centered on demonstrable data-engineering concepts.

## Interview discussion guide

The most valuable parts of this project are the decisions you can explain:

1. **Why Data Vault?** Hubs stabilize business identity, Links integrate relationships, and
   Satellites preserve source-aligned descriptive history without destructive updates.
2. **How is change detected?** Canonically ordered attributes produce a SHA-256 hashdiff. Only a
   hashdiff different from the latest Satellite version causes an insert.
3. **Why another dimensional model?** The Raw Vault optimizes auditability and integration; the star
   schema optimizes comprehension, aggregation, and BI access.
4. **What is the fact grain?** One row per claim. Declaring grain first prevents accidental
   duplication when joining customer and policy dimensions.
5. **How does the pipeline protect data?** It validates the batch before integration, enforces
   database constraints, reconciles the output, and commits only after all critical checks pass.
6. **How was performance improved?** The query predicate and selectivity motivated a partial covering
   index. `EXPLAIN (ANALYZE, BUFFERS)` proved lower page work and a faster access path.
7. **What would change in production?** Add CDC, effective-date handling, incremental marts,
   orchestration, secrets management, observability, backup/restore testing, and least-privilege roles.

The implementation is small enough to understand end to end, but complete enough to discuss
architecture, modeling, SQL, quality, performance, testing, and delivery in a Data Engineer interview.
