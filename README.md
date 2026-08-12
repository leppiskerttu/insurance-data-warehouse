# Insurance Data Warehouse

A portfolio-grade PostgreSQL warehouse for a fictional Finnish insurer. It turns deterministic,
synthetic customer, policy, and claim snapshots into a historized Data Vault 2.0 model and an
interview-friendly star schema. The SQL remains visible; Python only orchestrates the load.

> All people, identifiers, emails, and events are generated. The `.invalid` email domain cannot
> receive mail. No real personal or insurance data is used.

## Architecture

```mermaid
flowchart LR
  A["Synthetic CSV snapshots"] --> B["Source schema"]
  B --> C["Staging: standardize + validate"]
  C --> D["Raw Vault: Hubs + Links + Satellites"]
  D --> E["Analytics: SCD2 dimensions + claim fact"]
  E --> F["SQL analytics and EXPLAIN ANALYZE"]
  E --> G["Metabase BI dashboard"]
  C -. "critical quality gate" .-> C
  E -. "reconciliation gate" .-> E
```

| Layer | Responsibility |
|---|---|
| `source` | Current source-system snapshots loaded from generated CSV files |
| `staging` | Trim/case standardization and the batch validation boundary |
| `raw_vault` | Auditable business keys, relationships, and append-only descriptive history |
| `analytics` | Usable star schema optimized for business queries |

The pipeline is transactional: an exception rolls the database work back. Re-running the same
snapshot does not duplicate hubs, links, or satellites. Analytics is reproducibly rebuilt from the
vault. See [architecture](docs/architecture.md), [Data Vault](docs/data-vault.md), and
[dimensional model](docs/dimensional-model.md).

## Quick start on macOS

Prerequisites: Git, Python 3.11+ and Docker Desktop. Homebrew installations are optional:
`brew install git python` and install Docker Desktop from Docker's macOS installer.

```bash
cp .env.example .env
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
docker compose up -d --wait
make pipeline
make dashboard
make test
RUN_INTEGRATION=1 make test
make analytics
```

Open the provisioned dashboard at <http://localhost:3000>. Local credentials are configured in
`.env`; see [dashboard documentation](docs/dashboard.md). Metabase is a downstream demonstration,
not a replacement for the visible SQL transformations.

The default pipeline generates 20k customers, 50k policies, and 150k claims. For a fast smoke test:

```bash
CUSTOMER_COUNT=1000 POLICY_COUNT=2500 CLAIM_COUNT=7500 make pipeline
```

Inspect PostgreSQL without installing a local client:

```bash
docker compose exec postgres psql -U insurance -d insurance_dw
```

Useful psql commands are `\dn`, `\dt raw_vault.*`, `\dt analytics.*`, and
`\i /dev/stdin` when piping a local SQL file. To stop the server use `make db-down`; add `-v` to
`docker compose down` only when you intentionally want to delete the database volume.

## Models and grain

The Raw Vault contains `hub_customer`, `hub_policy`, `hub_claim`, links for customer-policy and
policy-claim relationships, and one descriptive satellite per hub. A SHA-256 hashdiff detects
attribute changes. The original version remains and the new version receives a new load timestamp.

The analytics model has `dim_customer` and `dim_policy` as SCD Type 2 dimensions, `dim_date`, and
`fact_claim`. **Fact grain: exactly one row per insurance claim in the latest vault snapshot.**
Measures include claim amount, processing days, and approved/rejected indicators. Surrogate keys
isolate facts from source business keys. Claims currently point to the current dimension members;
this consciously favors current-state portfolio reporting (see limitations below).

Run `make history-demo` after the initial pipeline to change fictional customer `C0000001` to
Helsinki and load it again. Both satellite versions remain. Queries for history and point-in-time
state are in [sql/queries/history.sql](sql/queries/history.sql).

## Data quality and testing

Before vault loading, SQL gates reject null keys, orphans, bad dates, negative monetary values, and
unknown statuses. After loading, reconciliation catches count mismatches, duplicate current
dimension members, and duplicate facts. Critical failures raise an exception and roll back the
transaction. PostgreSQL keys, uniqueness, checks, and foreign keys provide a second line of defense.

`pytest` covers deterministic relationship generation and the failure behavior of the quality gate.
With `RUN_INTEGRATION=1`, it also reconciles database layers and verifies satellite deduplication.
`ruff check` and `ruff format --check` are the lint/format gates.

## Analytics and performance

Readable examples cover yearly loss, policy types, cities, outcomes, and high-loss customers in
[sql/queries/analytics.sql](sql/queries/analytics.sql). The model indexes fact foreign keys because
they support common dimension joins. Partial dimension indexes target current-member filtering.
They are intentionally chosen from query access paths, not applied to every column.

[The performance walkthrough](docs/performance.md) shows how to record before/after
`EXPLAIN (ANALYZE, BUFFERS)` results for a selective rejected/high-value-claim query. It adds a small
partial covering index that can replace a sequential scan with an index-only scan. Actual timings
depend on hardware and cache state, so plans are generated locally rather than hard-coded.

## CI/CD

`azure-pipelines.yml` runs on an Ubuntu Microsoft-hosted agent, initializes its PostgreSQL service,
installs pinned dependencies, lints, builds a smaller warehouse, executes both quality gates, and
runs unit plus integration tests. The smaller CI volume saves build time without changing logic.
Secrets are environment variables; `.env` is ignored and only safe local defaults are documented.

## What this project demonstrates

- Relational design: deliberate data types, keys, constraints, normalized integration model, star schema.
- Data Vault 2.0: hash-keyed hubs and links, provenance, load timestamps, hashdiff historization.
- SQL/PostgreSQL: CTEs, windows, filtered indexes, COPY, transactions, plans, and set-based ELT.
- ETL/ELT: deterministic extraction generation, standardized staging, visible SQL transformations,
  idempotent loads, and reconciliation.
- Historical data: append-only satellites and SCD2 dimensions with point-in-time SQL.
- Quality: batch gates, database constraints, unit/integration tests, and fail-fast orchestration.
- Performance: access-path-driven indexes and an empirical `EXPLAIN ANALYZE` comparison.
- Engineering practice: modular Git-friendly layout, documented tradeoffs, environment configuration,
  Docker-based local operation, and Azure DevOps CI.
- Analytics delivery: stable reporting views and a reproducibly provisioned Metabase dashboard.

## Repository map

```text
pipeline/              lightweight Python orchestration and generator
sql/source/            source landing DDL
sql/staging/           standardization
sql/raw_vault/         Data Vault DDL and hashdiff load
sql/analytics/         star-schema build
sql/quality/           executable quality gates
sql/queries/           interview-ready analytics/history/performance SQL
tests/                 unit and opt-in integration tests
docs/                  architecture and modeling decisions
Metabase               Dockerized, API-provisioned BI consumer on port 3000
```

## Scope and limitations

This is a focused portfolio system, not a production claims platform. CSVs model full snapshots;
there is no CDC service, scheduler, encryption/key management, multi-active satellite, PIT/bridge
tables, or late-arriving correction workflow. Analytics is rebuilt rather than incrementally merged.
Those choices keep the core SQL inspectable. A production evolution would add object storage,
orchestration, incremental metadata, observability, secrets management, and restore testing.
