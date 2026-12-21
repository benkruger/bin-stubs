---
paths:
  - "**/app/{jobs,workers,sidekiq}/**"
---
# Rails Background Jobs

A job's memory and run time stay flat as its tables grow.

## The Rule

- Read a growing table by SQL aggregate, time-bounded query of only the
  columns used, or batches.
- Load data that many records in one run need once per run and pass it
  in.
- Enqueue one job for one event, however many records the event touches;
  the job finds its own work.
<!-- audited: 6eb4312986ed -->
