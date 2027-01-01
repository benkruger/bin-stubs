---
paths:
  - "**/app/**/*.rb"
---
# Rails Background Jobs

A job is safe to run again, on tables of any size.

## The Rule

- Enqueue a job after the transaction commits.
- Enqueue one job for one event; the job finds its own work.
- Read a growing table by SQL aggregate, time-bounded query of only the
  columns used, or batches.
- Load data that many records in one run need once per run and pass it
  in.
<!-- audited: 169e4ca1f6e4 -->
