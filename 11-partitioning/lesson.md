# Module 11 -- Table Partitioning

Partitioning splits one logically large table into smaller physical pieces.
PostgreSQL routes rows automatically, queries skip irrelevant partitions, and
maintenance (dropping old data, archiving) becomes trivial.

> **Reference:** <https://www.postgresql.org/docs/18/ddl-partitioning.html>

---

## 1. Why Partition?

| Benefit | Explanation |
|---------|-------------|
| **Query speed** | Partition pruning skips partitions that cannot contain matching rows. Hot data fits in memory. |
| **Bulk delete** | `DROP TABLE` or `DETACH PARTITION` is instant -- no row-by-row `DELETE`, no `VACUUM` overhead. |
| **Bulk load** | Load into a standalone table, then `ATTACH PARTITION` with minimal locking. |
| **Storage tiering** | Move cold partitions to slower/cheaper tablespaces. |

**Rule of thumb:** consider partitioning when a table exceeds the server's
physical memory, or when you regularly purge/archive old data.

---

## 2. Partitioning Methods

PostgreSQL supports three built-in methods:

### 2.1 Range Partitioning

Rows are routed by a continuous range of values (dates, numbers).
Bounds are **inclusive at the lower end, exclusive at the upper end**.

```
[lower_bound, upper_bound)
```

Best for: time-series data, sequential IDs, date-based retention.

### 2.2 List Partitioning

Rows are routed by explicit lists of discrete values.

Best for: categorical data (status, region, country).

### 2.3 Hash Partitioning

Rows are distributed by computing `hash(partition_key) % modulus`.
Each partition declares its `MODULUS` and `REMAINDER`.

Best for: even distribution when there is no natural range or category.

---

## 3. Declarative Partitioning Syntax

### 3.1 Create the Partitioned (Parent) Table

The parent stores **no data itself** -- it is a virtual routing layer.

```sql
CREATE TABLE events (
    id          BIGSERIAL,
    event_type  TEXT        NOT NULL,
    payload     JSONB,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
) PARTITION BY RANGE (created_at);
```

Key points:
- `PARTITION BY` goes after the column list.
- `RANGE`, `LIST`, or `HASH` followed by the **partition key** (one or more columns
  or expressions).
- No data can be inserted until at least one partition exists.

### 3.2 Create Partitions

#### Range

```sql
CREATE TABLE events_2024q1 PARTITION OF events
    FOR VALUES FROM ('2024-01-01') TO ('2024-04-01');

CREATE TABLE events_2024q2 PARTITION OF events
    FOR VALUES FROM ('2024-04-01') TO ('2024-07-01');

CREATE TABLE events_2024q3 PARTITION OF events
    FOR VALUES FROM ('2024-07-01') TO ('2024-10-01');

CREATE TABLE events_2024q4 PARTITION OF events
    FOR VALUES FROM ('2024-10-01') TO ('2025-01-01');
```

Because ranges are `[lower, upper)`, value `'2024-04-01'` belongs to Q2, not Q1.

#### List

```sql
CREATE TABLE orders_part (
    id          SERIAL,
    customer_id INT          NOT NULL,
    status      TEXT         NOT NULL,
    total       NUMERIC(12,2),
    placed_at   TIMESTAMPTZ  DEFAULT now()
) PARTITION BY LIST (status);

CREATE TABLE orders_active   PARTITION OF orders_part
    FOR VALUES IN ('pending', 'processing');

CREATE TABLE orders_shipping PARTITION OF orders_part
    FOR VALUES IN ('shipped');

CREATE TABLE orders_done     PARTITION OF orders_part
    FOR VALUES IN ('delivered');

CREATE TABLE orders_cancelled PARTITION OF orders_part
    FOR VALUES IN ('cancelled');
```

#### Hash

```sql
CREATE TABLE logs (
    id         BIGSERIAL,
    user_id    INT  NOT NULL,
    action     TEXT NOT NULL,
    created_at TIMESTAMPTZ DEFAULT now()
) PARTITION BY HASH (user_id);

CREATE TABLE logs_p0 PARTITION OF logs
    FOR VALUES WITH (MODULUS 4, REMAINDER 0);
CREATE TABLE logs_p1 PARTITION OF logs
    FOR VALUES WITH (MODULUS 4, REMAINDER 1);
CREATE TABLE logs_p2 PARTITION OF logs
    FOR VALUES WITH (MODULUS 4, REMAINDER 2);
CREATE TABLE logs_p3 PARTITION OF logs
    FOR VALUES WITH (MODULUS 4, REMAINDER 3);
```

### 3.3 Default Partition

Catches rows that don't match any existing partition:

```sql
CREATE TABLE events_default PARTITION OF events DEFAULT;
```

Without a default, inserting a row that matches no partition raises an error.

> **Warning:** when you later attach a new partition, PostgreSQL must scan the
> default partition to verify no existing rows belong in the new partition. Add
> a `CHECK` constraint on the default to avoid this expensive scan.

---

## 4. Indexes on Partitioned Tables

An index declared on the parent automatically creates matching indexes on
every existing and future partition:

```sql
CREATE INDEX ON events (created_at);
-- Creates events_2024q1_created_at_idx, events_2024q2_created_at_idx, etc.
```

### Unique / Primary Key Constraints

Unique constraints **must include all partition key columns**:

```sql
-- This WORKS: id + created_at includes the partition key
ALTER TABLE events ADD PRIMARY KEY (id, created_at);

-- This FAILS: id alone cannot be enforced across partitions
-- ALTER TABLE events ADD PRIMARY KEY (id);
```

This is the most important limitation to remember.

### Concurrent Index Creation (Avoid Long Locks)

For large, live tables you can build indexes partition by partition:

```sql
-- 1. Create an "invalid" index on the parent only
CREATE INDEX events_payload_idx ON ONLY events USING GIN (payload);

-- 2. Build per-partition indexes concurrently (no exclusive lock)
CREATE INDEX CONCURRENTLY events_2024q1_payload_idx
    ON events_2024q1 USING GIN (payload);
CREATE INDEX CONCURRENTLY events_2024q2_payload_idx
    ON events_2024q2 USING GIN (payload);
-- ... repeat for each partition

-- 3. Attach each partition index to the parent
ALTER INDEX events_payload_idx
    ATTACH PARTITION events_2024q1_payload_idx;
ALTER INDEX events_payload_idx
    ATTACH PARTITION events_2024q2_payload_idx;
-- Parent index becomes valid once all partitions are attached.
```

---

## 5. Partition Pruning

Partition pruning is the optimization that makes partitioning worthwhile.
The planner (or executor) excludes partitions that provably cannot contain
matching rows.

```sql
SET enable_partition_pruning = on;  -- default; always keep this on
```

### Plan-Time Pruning

When the `WHERE` clause uses constants:

```sql
EXPLAIN SELECT * FROM events
WHERE created_at >= '2024-07-01' AND created_at < '2024-10-01';
```

The plan will only scan `events_2024q3`. The other partitions don't appear at
all.

### Execution-Time Pruning

When the filter value is a parameter (prepared statement, subquery, nested
loop):

```sql
PREPARE q AS SELECT * FROM events WHERE created_at >= $1 AND created_at < $2;
EXECUTE q('2024-07-01', '2024-10-01');
```

`EXPLAIN ANALYZE` may show some partitions as `(never executed)` or report
`Subplans Removed: N` -- that's execution-time pruning at work.

### What Triggers Pruning

Pruning is driven by **partition bounds**, not by indexes. Conditions on the
partition key that match the bound definitions enable pruning:

| Condition | Pruning? |
|-----------|----------|
| `WHERE created_at = '2024-05-15'` | Yes |
| `WHERE created_at BETWEEN '2024-04-01' AND '2024-06-30'` | Yes |
| `WHERE extract(year FROM created_at) = 2024` | **No** -- expression hides the column |
| `WHERE created_at > now() - interval '90 days'` | At execution-time (immutable at runtime) |

---

## 6. Attaching and Detaching Partitions

### 6.1 ATTACH PARTITION

Convert a standalone table into a partition of an existing partitioned table:

```sql
-- 1. Create the table separately
CREATE TABLE events_2025q1 (LIKE events INCLUDING DEFAULTS INCLUDING CONSTRAINTS);

-- 2. (Optional but recommended) Add a CHECK constraint matching the bounds
--    This avoids a full table scan during ATTACH.
ALTER TABLE events_2025q1 ADD CONSTRAINT chk_2025q1
    CHECK (created_at >= '2025-01-01' AND created_at < '2025-04-01');

-- 3. Load data (COPY, INSERT, ETL, etc.)
\copy events_2025q1 FROM 'events_2025q1.csv' CSV HEADER

-- 4. Attach
ALTER TABLE events ATTACH PARTITION events_2025q1
    FOR VALUES FROM ('2025-01-01') TO ('2025-04-01');

-- 5. Drop the now-redundant CHECK constraint
ALTER TABLE events_2025q1 DROP CONSTRAINT chk_2025q1;
```

`ATTACH` requires only a `SHARE UPDATE EXCLUSIVE` lock on the parent -- much
lighter than `ACCESS EXCLUSIVE`.

### 6.2 DETACH PARTITION

Remove a partition from the hierarchy while keeping it as a standalone table:

```sql
-- Standard detach (ACCESS EXCLUSIVE lock on parent, brief)
ALTER TABLE events DETACH PARTITION events_2024q1;

-- Concurrent detach (SHARE UPDATE EXCLUSIVE lock -- better for live systems)
ALTER TABLE events DETACH PARTITION events_2024q1 CONCURRENTLY;
```

After detaching, the table still exists with all its data. You can:
- Archive it (`pg_dump`, move to cold storage)
- Query it independently
- `DROP TABLE events_2024q1;` to delete the data instantly

### 6.3 Dropping a Partition

If you just want to delete old data:

```sql
DROP TABLE events_2024q1;
```

This is **instantaneous** compared to `DELETE FROM events WHERE created_at <
'2024-04-01'` which would lock rows, generate WAL, and require `VACUUM`
afterwards.

---

## 7. Sub-Partitioning

A partition can itself be a partitioned table:

```sql
-- Parent: range by date
CREATE TABLE sales (
    id         BIGSERIAL,
    region     TEXT         NOT NULL,
    amount     NUMERIC(12,2),
    sold_at    TIMESTAMPTZ  NOT NULL
) PARTITION BY RANGE (sold_at);

-- Q1 partition: further partitioned by region (list)
CREATE TABLE sales_2024q1 PARTITION OF sales
    FOR VALUES FROM ('2024-01-01') TO ('2024-04-01')
    PARTITION BY LIST (region);

CREATE TABLE sales_2024q1_us PARTITION OF sales_2024q1
    FOR VALUES IN ('US');
CREATE TABLE sales_2024q1_eu PARTITION OF sales_2024q1
    FOR VALUES IN ('EU');
CREATE TABLE sales_2024q1_other PARTITION OF sales_2024q1
    DEFAULT;
```

> **Caution:** sub-partitioning multiplies the number of partitions quickly.
> Keep total partition count reasonable (low hundreds at most for OLTP; a few
> thousand is fine for data warehouse workloads). Each partition consumes
> memory and increases planning time.

---

## 8. Partition Key Updates

If an `UPDATE` changes the partition key so the row no longer belongs to its
current partition, PostgreSQL automatically moves it to the correct partition:

```sql
-- Row is in orders_active (status IN ('pending', 'processing'))
UPDATE orders_part SET status = 'shipped' WHERE id = 42;
-- Row is transparently moved to orders_shipping
```

This is handled internally as a `DELETE` + `INSERT` under the covers.

---

## 9. Practical Patterns

### 9.1 Time-Based Retention (Rolling Window)

```sql
-- Monthly partitions for a logs table
-- Each month, run:
--   1. Create next month's partition
--   2. Detach/drop the oldest partition

-- Create next month
CREATE TABLE logs_2025_04 PARTITION OF access_logs
    FOR VALUES FROM ('2025-04-01') TO ('2025-05-01');

-- Drop oldest (e.g., keep 12 months)
ALTER TABLE access_logs DETACH PARTITION logs_2024_04 CONCURRENTLY;
DROP TABLE logs_2024_04;
```

### 9.2 Pre-Attach Pattern for Bulk Loads

```sql
-- Build outside the partition tree
CREATE TABLE staging_events (LIKE events INCLUDING ALL);
ALTER TABLE staging_events ADD CONSTRAINT chk_range
    CHECK (created_at >= '2025-04-01' AND created_at < '2025-07-01');

-- Bulk load (no contention on the partitioned table)
COPY staging_events FROM '/data/events_q2.csv' CSV;

-- Create indexes (concurrently, on the standalone table)
CREATE INDEX ON staging_events (created_at);

-- Attach (fast: CHECK constraint avoids validation scan)
ALTER TABLE events ATTACH PARTITION staging_events
    FOR VALUES FROM ('2025-04-01') TO ('2025-07-01');

ALTER TABLE staging_events DROP CONSTRAINT chk_range;
```

### 9.3 Checking Partition Layout

```sql
-- List all partitions of a table
SELECT
    parent.relname  AS parent,
    child.relname   AS partition,
    pg_get_expr(child.relpartbound, child.oid) AS bounds
FROM pg_inherits
JOIN pg_class parent ON pg_inherits.inhparent = parent.oid
JOIN pg_class child  ON pg_inherits.inhrelid  = child.oid
WHERE parent.relname = 'events'
ORDER BY child.relname;
```

Or with psql:

```
\d+ events
```

---

## 10. Limitations to Keep in Mind

| Limitation | Detail |
|------------|--------|
| **Unique constraints must include partition key** | Cannot enforce global uniqueness on columns that exclude the partition key. |
| **No cross-partition foreign keys referencing** | Other tables cannot have a `FOREIGN KEY` pointing to a partitioned table (the partitioned table can reference others). |
| **`BEFORE ROW` triggers** | Cannot change which partition a row is routed to on `INSERT`. |
| **`TRUNCATE ONLY`** | Cannot truncate only the parent (it has no data). |
| **No extra columns** | Partitions must have exactly the same columns as the parent. |
| **Temporary/permanent mixing** | All partitions must be the same persistence type as the parent. |

---

## 11. Constraint Exclusion (Legacy)

Before declarative partitioning (pre-PG 10), partitioning was done with table
inheritance and `CHECK` constraints. The planner uses **constraint exclusion**
to skip child tables whose `CHECK` constraints contradict the `WHERE` clause.

```sql
SET constraint_exclusion = partition;  -- default, recommended
```

Declarative partition pruning is faster and more capable (supports
execution-time pruning). Use declarative partitioning for all new work.

---

## 12. When NOT to Partition

- **Small tables** -- partitioning adds overhead with no benefit.
- **Queries never filter on partition key** -- no pruning happens, every
  query scans all partitions (worse than a single table).
- **Need global unique constraints** on non-partition-key columns -- not
  possible with partitioning.
- **Many small partitions for OLTP** -- increased planning time and memory
  per session.

---

## Summary

| Concept | Key Syntax |
|---------|-----------|
| Create partitioned table | `CREATE TABLE t (...) PARTITION BY RANGE\|LIST\|HASH (key)` |
| Range partition | `FOR VALUES FROM (...) TO (...)` |
| List partition | `FOR VALUES IN (...)` |
| Hash partition | `FOR VALUES WITH (MODULUS m, REMAINDER r)` |
| Default partition | `CREATE TABLE t_default PARTITION OF t DEFAULT` |
| Attach | `ALTER TABLE t ATTACH PARTITION p FOR VALUES ...` |
| Detach | `ALTER TABLE t DETACH PARTITION p [CONCURRENTLY]` |
| Index on parent | `CREATE INDEX ON t (col)` -- propagates to all partitions |
| Enable pruning | `SET enable_partition_pruning = on` (default) |
| Inspect partitions | `\d+ table_name` or query `pg_inherits` |
