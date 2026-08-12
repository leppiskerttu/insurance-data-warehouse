# Architecture decisions

The generator is deterministic so failures are reproducible. CSV represents a realistic file-based
snapshot boundary, PostgreSQL `COPY` makes landing efficient, and unlogged staging tables emphasize
their transient nature. Staging is replaced per batch; the Raw Vault and its history are not.

Python owns sequencing, transactions, and failure propagation. SQL owns business transformations.
This division makes every transformation reviewable without introducing a framework-specific DSL.
One connection and transaction cover the database build, so any critical gate or load error rolls
back the batch.

Full star-schema rebuilds are a conscious simplification. At this data size they are understandable,
repeatable, and avoid disguising the modeling lesson behind incremental-control infrastructure.

