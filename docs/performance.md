# Performance experiment

The experiment asks for rejected claims of at least EUR 24,000. Rejected claims are about 10% of
the generated population and the amount threshold is selective, making a partial index credible.

Run it after `make pipeline`:

```bash
docker compose exec -T postgres psql -U insurance -d insurance_dw \
  < sql/queries/performance.sql | tee data/performance/explain.txt
```

The script captures both plans with `ANALYZE` and `BUFFERS`:

1. Without the specialized index, expect a sequential scan that reads most fact-table pages and
   discards rows with a filter.
2. It creates `(claim_amount) INCLUDE (claim_id) WHERE claim_status='Rejected'`. The predicate keeps
   the index far smaller than a whole-table index; the included claim ID lets PostgreSQL satisfy the
   projection from the index.
3. After `ANALYZE`, expect a partial index-only/index scan, fewer buffers, and lower execution time.

Compare scan node, `Rows Removed by Filter`, shared buffer reads/hits, planning time, and execution
time. Run both plans several times or restart PostgreSQL when comparing cold-cache results. Exact
milliseconds should not be committed as universal evidence: they vary by laptop, cache, PostgreSQL
version, and generated volume. If the planner reasonably chooses a sequential scan on the small CI
dataset, use the default 150k claims or raise `CLAIM_COUNT` to 500000.

## Verified reference run

On the macOS development machine with 150,000 facts, PostgreSQL 16 chose these nodes:

| | Before | After |
|---|---:|---:|
| Scan | Parallel sequential | Bitmap index + heap |
| Rows returned | 582 | 582 |
| Fact heap buffers | 3,326 | 534 |
| Execution time | 15.659 ms | 0.719 ms |

The measured run was about 21.8x faster and touched about 84% fewer fact heap buffers. The important
evidence is the change in access path and buffer work, rather than a portable promise about timing.
The full locally generated plans are saved by the documented command under `data/performance/` and
are intentionally Git-ignored because they describe one machine and cache state.
