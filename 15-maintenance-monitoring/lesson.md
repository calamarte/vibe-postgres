# Module 15 -- Maintenance and Monitoring

A PostgreSQL database needs regular maintenance: dead tuples must be cleaned
up, planner statistics must stay current, and you need visibility into what
the server is doing. This module covers `VACUUM`, `ANALYZE`, `REINDEX`, and
the system views that let you monitor everything.

> **References:**
> - Routine vacuuming: <https://www.postgresql.org/docs/18/routine-vacuuming.html>
> - Monitoring stats: <https://www.postgresql.org/docs/18/monitoring-stats.html>

---

## 1. Why Maintenance Matters (MVCC Recap)

PostgreSQL uses MVCC (Module 10). When a row is updated or deleted, the old
version is not removed immediately -- it remains until no transaction can see
it. These **dead tuples** accumulate and must be reclaimed.

If you never vacuum:
1. Tables and indexes grow without bound (bloat).
2. The planner's row-count estimates become stale (bad plans).
3. Transaction ID (XID) wraparound can cause **data loss**.

---

## 2. VACUUM

### 2.1 What It Does

| Action | Detail |
|--------|--------|
| Reclaims dead tuples | Marks space for reuse within the table |
| Updates free-space map | So future INSERTs can reuse freed space |
| Updates visibility map | Enables index-only scans |
| Freezes old XIDs | Prevents transaction ID wraparound |

### 2.2 Basic Syntax

```sql
VACUUM;                          -- all tables in current database
VACUUM orders;                   -- one table
VACUUM (VERBOSE) orders;         -- with progress output
VACUUM (ANALYZE) orders;         -- vacuum + update stats in one pass
VACUUM (VERBOSE, ANALYZE) orders;
```

### 2.3 VACUUM vs VACUUM FULL

| | `VACUUM` | `VACUUM FULL` |
|---|---------|---------------|
| Lock | `SHARE UPDATE EXCLUSIVE` (reads/writes OK) | `ACCESS EXCLUSIVE` (blocks everything) |
| Speed | Fast | Slow (rewrites entire table) |
| Space returned to OS? | No (space reused internally) | Yes (compacts table) |
| When to use | **Regularly** | Only when table is severely bloated |

> **Rule:** frequent `VACUUM` avoids ever needing `VACUUM FULL`.

### 2.4 Useful Options

```sql
VACUUM (
    VERBOSE,            -- print progress
    ANALYZE,            -- update planner stats
    SKIP_LOCKED,        -- skip tables you can't lock
    INDEX_CLEANUP AUTO, -- auto-decide on index cleanup
    FREEZE              -- aggressively freeze all tuples
) table_name;
```

---

## 3. ANALYZE

Updates planner statistics (row counts, value distribution, most common
values, histogram bounds). The planner cannot make good decisions without
current stats.

```sql
ANALYZE;                           -- whole database
ANALYZE orders;                    -- one table
ANALYZE orders (total, status);    -- specific columns
```

ANALYZE uses random sampling -- it's fast even on large tables.

### 3.1 Statistics Target

Controls histogram detail (more buckets = more accurate estimates):

```sql
-- Per-column
ALTER TABLE orders ALTER COLUMN status SET STATISTICS 500;

-- Database-wide default
SET default_statistics_target = 200;  -- default is 100
```

Increase for columns with many distinct values used in WHERE clauses.

---

## 4. REINDEX

Rebuilds an index from scratch. Needed when an index is bloated or corrupted.

```sql
REINDEX INDEX idx_orders_status;           -- one index
REINDEX TABLE orders;                      -- all indexes on a table
REINDEX DATABASE course;                   -- all indexes in database

-- CONCURRENTLY: no lock that blocks writes (PG 12+)
REINDEX INDEX CONCURRENTLY idx_orders_status;
REINDEX TABLE CONCURRENTLY orders;
```

Use `REINDEX CONCURRENTLY` in production to avoid downtime.

---

## 5. Transaction ID Wraparound

This is the most critical reason to never disable autovacuum.

### 5.1 The Problem

PostgreSQL uses 32-bit transaction IDs (~4 billion values). After ~2 billion
transactions without freezing, old rows appear to be "in the future" and
become invisible -- **data loss**.

### 5.2 How VACUUM Prevents It

VACUUM **freezes** old row versions by marking them with a special
`FrozenTransactionId`. Frozen rows are always visible regardless of the
current XID counter.

### 5.3 Key Parameters

| Parameter | Default | Purpose |
|-----------|---------|---------|
| `vacuum_freeze_min_age` | 50M | Min XID age before freezing |
| `vacuum_freeze_table_age` | 150M | Trigger aggressive vacuum (scan all pages) |
| `autovacuum_freeze_max_age` | 200M | Force vacuum even if autovacuum is off |

### 5.4 Monitoring XID Age

```sql
-- Per table
SELECT
    c.oid::regclass           AS table_name,
    age(c.relfrozenxid)       AS xid_age,
    mxid_age(c.relminmxid)    AS mxid_age
FROM pg_class c
WHERE c.relkind IN ('r', 'm')
ORDER BY age(c.relfrozenxid) DESC
LIMIT 10;

-- Per database
SELECT datname, age(datfrozenxid) AS xid_age
FROM pg_database
ORDER BY xid_age DESC;
```

If `xid_age` approaches 200 million, autovacuum should kick in. If it
approaches 2 billion, you have an emergency.

### 5.5 Warning Signs

| Stage | Message |
|-------|---------|
| 40M from wraparound | `WARNING: database must be vacuumed within N transactions` |
| 3M from wraparound | `ERROR: database is not accepting commands that assign new XIDs` |

At the error stage, only read-only queries and VACUUM work.

---

## 6. Monitoring Views

### 6.1 pg_stat_activity -- What's Running Now

```sql
SELECT
    pid,
    usename,
    datname,
    state,                 -- 'active', 'idle', 'idle in transaction'
    wait_event_type,
    wait_event,
    query_start,
    substr(query, 1, 80)   AS query
FROM pg_stat_activity
WHERE state = 'active'
  AND pid <> pg_backend_pid()
ORDER BY query_start;
```

#### Find Idle-in-Transaction Sessions (Danger!)

```sql
SELECT pid, usename, state, xact_start,
       now() - xact_start AS duration
FROM pg_stat_activity
WHERE state = 'idle in transaction'
  AND xact_start < now() - interval '5 minutes';
```

These hold locks and prevent VACUUM from reclaiming tuples.

### 6.2 pg_stat_user_tables -- Table Health

```sql
SELECT
    schemaname,
    relname,
    n_live_tup,
    n_dead_tup,
    round(100.0 * n_dead_tup / nullif(n_live_tup + n_dead_tup, 0), 1) AS dead_pct,
    last_vacuum,
    last_autovacuum,
    last_analyze,
    last_autoanalyze
FROM pg_stat_user_tables
ORDER BY n_dead_tup DESC;
```

### 6.3 pg_stat_user_indexes -- Index Usage

```sql
SELECT
    schemaname,
    relname        AS table_name,
    indexrelname    AS index_name,
    idx_scan,
    pg_size_pretty(pg_relation_size(indexrelid)) AS index_size
FROM pg_stat_user_indexes
ORDER BY idx_scan, pg_relation_size(indexrelid) DESC;
```

### 6.4 Finding Unused Indexes

Indexes that are never scanned waste space and slow down writes:

```sql
SELECT
    schemaname,
    relname        AS table_name,
    indexrelname    AS index_name,
    idx_scan,
    pg_size_pretty(pg_relation_size(indexrelid)) AS size
FROM pg_stat_user_indexes
WHERE idx_scan = 0
  AND indexrelname NOT LIKE '%_pkey'   -- keep primary keys
ORDER BY pg_relation_size(indexrelid) DESC;
```

### 6.5 pg_statio_user_tables -- Cache Hit Ratio

```sql
-- Per table
SELECT
    relname,
    heap_blks_hit,
    heap_blks_read,
    round(
        100.0 * heap_blks_hit / nullif(heap_blks_hit + heap_blks_read, 0), 1
    ) AS hit_pct
FROM pg_statio_user_tables
WHERE heap_blks_hit + heap_blks_read > 0
ORDER BY hit_pct;

-- Database-wide
SELECT
    round(
        100.0 * sum(heap_blks_hit) /
        nullif(sum(heap_blks_hit) + sum(heap_blks_read), 0), 2
    ) AS cache_hit_ratio
FROM pg_statio_user_tables;
```

A healthy cache hit ratio is **> 99%** for OLTP workloads.

### 6.6 pg_stat_database -- Database Overview

```sql
SELECT
    datname,
    numbackends,
    xact_commit,
    xact_rollback,
    deadlocks,
    round(
        100.0 * blks_hit / nullif(blks_hit + blks_read, 0), 2
    ) AS cache_hit_ratio
FROM pg_stat_database
WHERE datname = current_database();
```

### 6.7 pg_stat_progress_vacuum -- Live VACUUM Progress

```sql
SELECT
    pid,
    relid::regclass    AS table_name,
    phase,
    heap_blks_total,
    heap_blks_scanned,
    heap_blks_vacuumed,
    round(
        100.0 * heap_blks_vacuumed / nullif(heap_blks_total, 0), 1
    ) AS progress_pct
FROM pg_stat_progress_vacuum;
```

---

## 7. Table and Index Sizes

```sql
-- Table sizes (including toast and indexes)
SELECT
    relname,
    pg_size_pretty(pg_total_relation_size(oid))   AS total,
    pg_size_pretty(pg_relation_size(oid))          AS table_only,
    pg_size_pretty(pg_indexes_size(oid))           AS indexes
FROM pg_class
WHERE relkind = 'r' AND relnamespace = 'public'::regnamespace
ORDER BY pg_total_relation_size(oid) DESC;

-- Database size
SELECT pg_size_pretty(pg_database_size(current_database()));
```

---

## 8. pg_stat_statements -- Top Queries

The extension we enabled in `docker-compose.yml` tracks cumulative stats for
all normalized queries.

```sql
SELECT
    substr(query, 1, 60)                     AS query,
    calls,
    round(total_exec_time::numeric, 2)       AS total_ms,
    round(mean_exec_time::numeric, 2)        AS avg_ms,
    rows
FROM pg_stat_statements
WHERE dbid = (SELECT oid FROM pg_database WHERE datname = current_database())
ORDER BY total_exec_time DESC
LIMIT 10;
```

Reset: `SELECT pg_stat_statements_reset();`

---

## 9. Locks and Blocking Queries

### 9.1 Who is Blocking Whom

```sql
SELECT
    blocked.pid           AS blocked_pid,
    blocked.query         AS blocked_query,
    blocking.pid          AS blocking_pid,
    blocking.query        AS blocking_query
FROM pg_stat_activity blocked
JOIN pg_locks bl ON bl.pid = blocked.pid
JOIN pg_locks bk ON bk.locktype = bl.locktype
    AND bk.database IS NOT DISTINCT FROM bl.database
    AND bk.relation IS NOT DISTINCT FROM bl.relation
    AND bk.page IS NOT DISTINCT FROM bl.page
    AND bk.tuple IS NOT DISTINCT FROM bl.tuple
    AND bk.pid <> bl.pid
    AND bk.granted
    AND NOT bl.granted
JOIN pg_stat_activity blocking ON blocking.pid = bk.pid;
```

### 9.2 Terminate a Blocking Backend

```sql
-- Gentle: cancel current query
SELECT pg_cancel_backend(pid);

-- Force: terminate connection
SELECT pg_terminate_backend(pid);
```

---

## 10. Resetting Statistics

```sql
-- Reset all stats for current database
SELECT pg_stat_reset();

-- Reset shared stats (bgwriter, WAL, etc.)
SELECT pg_stat_reset_shared('bgwriter');

-- Reset pg_stat_statements
SELECT pg_stat_statements_reset();
```

---

## 11. Maintenance Checklist

| Task | Frequency | How |
|------|-----------|-----|
| VACUUM + ANALYZE | Continuous | Autovacuum (enabled by default) |
| Monitor dead tuples | Daily | `pg_stat_user_tables.n_dead_tup` |
| Monitor XID age | Weekly | `age(relfrozenxid)` |
| Check unused indexes | Monthly | `pg_stat_user_indexes.idx_scan = 0` |
| Check table bloat | Monthly | dead_pct from `pg_stat_user_tables` |
| Review slow queries | Weekly | `pg_stat_statements` or `log_min_duration_statement` |
| Check cache hit ratio | Weekly | `pg_statio_user_tables` > 99% |
| Review locks | As needed | `pg_stat_activity` + `pg_locks` |
| REINDEX bloated indexes | As needed | `REINDEX CONCURRENTLY` |
| Backup verification | Daily | Test restores |

---

## Summary

| Concept | Key Command / View |
|---------|-------------------|
| Clean dead tuples | `VACUUM` (or autovacuum) |
| Compact table | `VACUUM FULL` (use sparingly) |
| Update stats | `ANALYZE` |
| Rebuild indexes | `REINDEX CONCURRENTLY` |
| XID age | `SELECT age(relfrozenxid) FROM pg_class` |
| Current activity | `pg_stat_activity` |
| Table health | `pg_stat_user_tables` |
| Index usage | `pg_stat_user_indexes` |
| Cache efficiency | `pg_statio_user_tables` |
| Top queries | `pg_stat_statements` |
| VACUUM progress | `pg_stat_progress_vacuum` |
| Object sizes | `pg_size_pretty(pg_total_relation_size(...))` |
