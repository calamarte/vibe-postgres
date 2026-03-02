# Module 13 -- Server Configuration

PostgreSQL exposes hundreds of parameters that control memory, WAL, checkpoints,
autovacuum, logging, and more. Knowing the important ones and how to change them
safely is essential for production work.

> **Reference:** <https://www.postgresql.org/docs/18/runtime-config.html>

---

## 1. How Parameters Are Set

### 1.1 Configuration Files

| File | Purpose |
|------|---------|
| `postgresql.conf` | Main config file (inside `PGDATA`) |
| `postgresql.auto.conf` | Written by `ALTER SYSTEM`; overrides `.conf` |
| `pg_hba.conf` | Client authentication rules |

Find the location:

```sql
SHOW config_file;
SHOW hba_file;
SHOW data_directory;
```

### 1.2 Ways to Change a Parameter

| Method | Scope | Survives restart? |
|--------|-------|-------------------|
| Edit `postgresql.conf` + `pg_ctl reload` | Cluster | Yes |
| `ALTER SYSTEM SET param = value;` + `SELECT pg_reload_conf();` | Cluster | Yes (writes to `postgresql.auto.conf`) |
| `SET param = value;` | Current session | No |
| `SET LOCAL param = value;` | Current transaction | No |
| `ALTER DATABASE db SET param = value;` | Per-database | Yes |
| `ALTER ROLE role SET param = value;` | Per-role | Yes |

### 1.3 Parameter Context (When Changes Take Effect)

| Context | Takes effect |
|---------|-------------|
| `postmaster` | Server restart only (`shared_buffers`, `max_connections`, `wal_level`) |
| `sighup` | After reload (`work_mem` default, `log_*`, autovacuum settings) |
| `superuser` | Any superuser can change per-session |
| `user` | Any user can change per-session |

Check any parameter's context:

```sql
SELECT name, setting, context
FROM pg_settings
WHERE name = 'shared_buffers';
```

### 1.4 Viewing Current Settings

```sql
SHOW work_mem;
SHOW ALL;

-- More detail with pg_settings
SELECT name, setting, unit, source, context
FROM pg_settings
WHERE name LIKE '%mem%';
```

### 1.5 Resetting

```sql
-- Session-level
RESET work_mem;
RESET ALL;

-- Cluster-level (undo ALTER SYSTEM)
ALTER SYSTEM RESET work_mem;
SELECT pg_reload_conf();
```

---

## 2. Memory Parameters

These are the parameters that have the biggest impact on performance.

### 2.1 shared_buffers

PostgreSQL's main cache for table and index data (shared across all
connections).

| Detail | Value |
|--------|-------|
| Default | 128 MB |
| Context | `postmaster` (restart required) |
| Recommendation | **25% of system RAM** for dedicated servers |

```sql
-- In postgresql.conf or ALTER SYSTEM
ALTER SYSTEM SET shared_buffers = '4GB';
-- Requires restart
```

> Don't exceed ~40% of RAM. The OS filesystem cache handles the rest.

### 2.2 work_mem

Memory per **sort or hash operation** (not per query, not per connection).
A complex query with multiple sorts/joins may use several multiples.

| Detail | Value |
|--------|-------|
| Default | 4 MB |
| Context | `user` (can change per-session) |
| Formula | `(RAM - shared_buffers) / (max_connections × 2)` as rough guide |

```sql
-- Bump for an expensive analytics query
SET work_mem = '256MB';
SELECT ... ORDER BY ... GROUP BY ...;
RESET work_mem;
```

When `work_mem` is exhausted, PostgreSQL spills to temporary disk files. Check
`log_temp_files = 0` to detect this.

### 2.3 maintenance_work_mem

Memory for maintenance operations: `VACUUM`, `CREATE INDEX`, `ALTER TABLE ADD
FOREIGN KEY`.

| Detail | Value |
|--------|-------|
| Default | 64 MB |
| Context | `user` |
| Recommendation | 256 MB – 2 GB on dedicated servers |

```sql
ALTER SYSTEM SET maintenance_work_mem = '512MB';
```

### 2.4 effective_cache_size

Not an allocation -- a **hint to the planner** about how much OS cache is
available. Affects index vs. sequential scan decisions.

| Detail | Value |
|--------|-------|
| Default | 4 GB |
| Context | `user` |
| Recommendation | **50-75% of system RAM** |

```sql
ALTER SYSTEM SET effective_cache_size = '12GB';
```

### 2.5 Quick Reference by Server Size

| RAM | shared_buffers | work_mem | maintenance_work_mem | effective_cache_size |
|-----|----------------|----------|----------------------|----------------------|
| 1 GB | 256 MB | 4 MB | 64 MB | 768 MB |
| 4 GB | 1 GB | 8 MB | 256 MB | 3 GB |
| 16 GB | 4 GB | 32 MB | 512 MB | 12 GB |
| 64 GB | 16 GB | 128 MB | 2 GB | 48 GB |

---

## 3. WAL and Checkpoints

WAL (Write-Ahead Log) ensures crash recovery. Checkpoints flush dirty pages
to disk.

### 3.1 wal_level

| Value | Enables |
|-------|---------|
| `minimal` | Crash recovery only (no replication, no PITR) |
| `replica` | **Default.** Streaming replication + archiving + PITR |
| `logical` | Above + logical replication/decoding |

```sql
ALTER SYSTEM SET wal_level = 'logical';  -- requires restart
```

### 3.2 Checkpoint Parameters

| Parameter | Default | Purpose |
|-----------|---------|---------|
| `max_wal_size` | 1 GB | Trigger checkpoint when WAL reaches this size |
| `min_wal_size` | 80 MB | Recycle (not delete) WAL files down to this size |
| `checkpoint_timeout` | 5 min | Maximum time between checkpoints |
| `checkpoint_completion_target` | 0.9 | Spread I/O across 90% of the interval |

For write-heavy workloads:

```sql
ALTER SYSTEM SET max_wal_size = '4GB';
ALTER SYSTEM SET checkpoint_timeout = '15min';
```

### 3.3 synchronous_commit

Controls durability guarantees per transaction:

| Value | Behaviour |
|-------|-----------|
| `on` | **Default.** Wait for local WAL flush |
| `off` | Return success before flush (up to ~600ms data risk on crash) |
| `local` | Wait for local flush, don't wait for replicas |
| `remote_write` | Wait for replica to write (not flush) |
| `remote_apply` | Wait for replica to apply (strongest) |

```sql
-- For a batch of non-critical inserts:
BEGIN;
SET LOCAL synchronous_commit = off;
INSERT INTO logs ...;   -- thousands of rows
COMMIT;                 -- much faster, slight data risk
```

### 3.4 wal_buffers

Shared memory for WAL data not yet flushed.

| Detail | Value |
|--------|-------|
| Default | `-1` (auto: 1/32 of `shared_buffers`, max 16 MB) |
| Recommendation | 16 MB for busy servers |

### 3.5 wal_compression

Compress full-page images in WAL to reduce volume:

```sql
ALTER SYSTEM SET wal_compression = 'lz4';  -- or 'zstd', 'pglz'
```

---

## 4. Autovacuum

Autovacuum reclaims dead tuples (from MVCC) and updates planner statistics.
**Never disable it in production.**

### 4.1 Key Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `autovacuum` | `on` | Enable the daemon |
| `autovacuum_max_workers` | 3 | Concurrent vacuum workers |
| `autovacuum_naptime` | 1 min | Delay between checks per database |
| `autovacuum_vacuum_threshold` | 50 | Min dead tuples to trigger VACUUM |
| `autovacuum_vacuum_scale_factor` | 0.2 | + 20% of table rows |
| `autovacuum_analyze_threshold` | 50 | Min changed rows to trigger ANALYZE |
| `autovacuum_analyze_scale_factor` | 0.1 | + 10% of table rows |
| `autovacuum_vacuum_cost_delay` | 2 ms | I/O throttle (lower = more aggressive) |
| `autovacuum_freeze_max_age` | 200M | Force VACUUM to prevent XID wraparound |

### 4.2 Trigger Formula

VACUUM is triggered when:

```
dead_tuples > autovacuum_vacuum_threshold
              + autovacuum_vacuum_scale_factor × table_size
```

ANALYZE is triggered when:

```
changed_tuples > autovacuum_analyze_threshold
                 + autovacuum_analyze_scale_factor × table_size
```

### 4.3 Per-Table Overrides

Scale factors become problematic for large tables (20% of a 100M-row table =
20M dead tuples before vacuum). Override per-table:

```sql
ALTER TABLE huge_events SET (
    autovacuum_vacuum_scale_factor = 0.01,   -- 1% instead of 20%
    autovacuum_vacuum_threshold = 1000,
    autovacuum_analyze_scale_factor = 0.005
);
```

### 4.4 Making Autovacuum More Aggressive

```sql
-- More workers
ALTER SYSTEM SET autovacuum_max_workers = 6;

-- Check more often
ALTER SYSTEM SET autovacuum_naptime = '30s';

-- Less throttling (faster vacuuming, more I/O)
ALTER SYSTEM SET autovacuum_vacuum_cost_delay = '0';
```

---

## 5. Logging

Good logging is essential for debugging slow queries and understanding system
behaviour.

### 5.1 Where to Log

```sql
ALTER SYSTEM SET log_destination = 'stderr';
ALTER SYSTEM SET logging_collector = on;       -- requires restart
ALTER SYSTEM SET log_directory = 'log';
ALTER SYSTEM SET log_filename = 'postgresql-%Y-%m-%d.log';
```

### 5.2 What to Log

| Parameter | Default | Recommended |
|-----------|---------|-------------|
| `log_statement` | `none` | `ddl` or `mod` for production |
| `log_min_duration_statement` | `-1` (off) | `250` (log queries > 250ms) |
| `log_checkpoints` | `on` | `on` |
| `log_connections` | `off` | `'all'` |
| `log_disconnections` | `off` | `on` |
| `log_lock_waits` | `off` | `on` |
| `log_temp_files` | `-1` | `0` (log all temp file usage) |
| `log_autovacuum_min_duration` | `10min` | `0` (log all autovacuum) |

### 5.3 log_line_prefix

Customize the prefix for each log line:

| Placeholder | Meaning |
|-------------|---------|
| `%m` | Timestamp (ms) |
| `%p` | PID |
| `%u` | Username |
| `%d` | Database |
| `%a` | Application name |
| `%e` | SQLSTATE |

```sql
ALTER SYSTEM SET log_line_prefix = '%m [%p] %u@%d ';
```

### 5.4 pg_stat_statements

The extension we enabled in `docker-compose.yml` tracks execution statistics
for all queries:

```sql
SELECT
    substr(query, 1, 80)  AS query_preview,
    calls,
    round(total_exec_time::numeric, 2) AS total_ms,
    round(mean_exec_time::numeric, 2)  AS avg_ms,
    rows
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 10;
```

Reset counters: `SELECT pg_stat_statements_reset();`

---

## 6. Connection Settings

| Parameter | Default | Description |
|-----------|---------|-------------|
| `max_connections` | 100 | Maximum concurrent connections (restart required) |
| `superuser_reserved_connections` | 3 | Slots reserved for superusers |

> For high-concurrency apps, use a connection pooler (PgBouncer) rather than
> raising `max_connections` beyond ~200-300. Each connection consumes ~5-10 MB.

---

## 7. Applying Changes Safely

1. Check the parameter context first:

```sql
SELECT name, context FROM pg_settings WHERE name = 'shared_buffers';
-- context = 'postmaster' -> needs restart
```

2. For `sighup` parameters, reload without downtime:

```sql
ALTER SYSTEM SET log_min_duration_statement = 500;
SELECT pg_reload_conf();
```

3. For `postmaster` parameters, you must restart:

```bash
docker restart pg-course
```

4. Verify the change took effect:

```sql
SHOW log_min_duration_statement;
-- or
SELECT name, setting, source FROM pg_settings
WHERE name = 'log_min_duration_statement';
```

The `source` column tells you where the current value comes from:
`default`, `configuration file`, `override`, `session`, etc.

---

## Summary

| Area | Key Parameters |
|------|---------------|
| Memory | `shared_buffers`, `work_mem`, `maintenance_work_mem`, `effective_cache_size` |
| WAL | `wal_level`, `max_wal_size`, `checkpoint_timeout`, `synchronous_commit` |
| Autovacuum | `autovacuum_vacuum_scale_factor`, `autovacuum_analyze_scale_factor`, per-table overrides |
| Logging | `log_min_duration_statement`, `log_statement`, `log_line_prefix`, `pg_stat_statements` |
| Connections | `max_connections` + connection pooler |
| How to set | `ALTER SYSTEM` + `pg_reload_conf()` or restart |
| How to check | `SHOW param`, `pg_settings` view |

---

## Further Reading

- [PostgreSQL 18 -- Server Configuration](https://www.postgresql.org/docs/18/runtime-config.html)
- [PostgreSQL 18 -- Resource Consumption (Memory)](https://www.postgresql.org/docs/18/runtime-config-resource.html)
- [PostgreSQL 18 -- Write Ahead Log](https://www.postgresql.org/docs/18/runtime-config-wal.html)
- [PostgreSQL 18 -- Autovacuum](https://www.postgresql.org/docs/18/runtime-config-autovacuum.html)
- [PostgreSQL 18 -- Error Reporting and Logging](https://www.postgresql.org/docs/18/runtime-config-logging.html)
- [PostgreSQL 18 -- Connections and Authentication](https://www.postgresql.org/docs/18/runtime-config-connection.html)
- [PostgreSQL 18 -- pg_settings View](https://www.postgresql.org/docs/18/view-pg-settings.html)
