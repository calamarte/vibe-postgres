# Module 08 -- Query Optimization

Writing correct SQL is step one. Making it fast is step two. PostgreSQL's query
planner is remarkably sophisticated, but understanding how it thinks lets you
write queries that play to its strengths and diagnose bottlenecks when they
appear.

> **Reference:** <https://www.postgresql.org/docs/18/using-explain.html>

---

## 1. EXPLAIN -- Reading Query Plans

`EXPLAIN` shows the **execution plan** the planner chose for a query. It is the
most important tool for understanding and optimising query performance.

### EXPLAIN vs EXPLAIN ANALYZE

| Command | Executes the query? | Shows estimates? | Shows actuals? |
|---------|--------------------:|:----------------:|:--------------:|
| `EXPLAIN` | No | Yes | No |
| `EXPLAIN ANALYZE` | **Yes** | Yes | **Yes** |

```sql
-- Estimated plan only (safe, does not run the query)
EXPLAIN SELECT * FROM orders WHERE total > 1000;

-- Estimated + actual (runs the query!)
EXPLAIN ANALYZE SELECT * FROM orders WHERE total > 1000;
```

**Warning:** `EXPLAIN ANALYZE` actually executes the query. For `UPDATE`,
`DELETE`, or `INSERT` statements, wrap in a transaction and `ROLLBACK`:

```sql
BEGIN;
EXPLAIN ANALYZE UPDATE orders SET total = total * 1.1 WHERE status = 'pending';
ROLLBACK;
```

### Useful EXPLAIN options

```sql
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
    SELECT * FROM products WHERE category_id = 2;
```

| Option | Effect |
|--------|--------|
| `ANALYZE` | Actually execute; show actual times and rows |
| `BUFFERS` | Show buffer hit/read/write counts |
| `COSTS` | Show cost estimates (default: on) |
| `TIMING` | Show per-node timing (default: on with ANALYZE) |
| `FORMAT` | `TEXT` (default), `JSON`, `YAML`, `XML` |

---

## 2. Anatomy of a Query Plan

```sql
EXPLAIN ANALYZE
SELECT c.first_name, o.total
FROM customers c
JOIN orders o ON o.customer_id = c.id
WHERE o.status = 'delivered'
ORDER BY o.total DESC
LIMIT 5;
```

A plan is a **tree of nodes**. Each node:
1. Receives rows from its child nodes
2. Processes them (filter, join, sort, ...)
3. Passes rows to its parent node

### Cost format

```
Node Type  (cost=startup..total rows=estimated_rows width=avg_bytes)
           (actual time=startup..total rows=actual_rows loops=N)
```

- **startup cost:** time before the node can emit its first row
- **total cost:** time to emit all rows
- **rows:** estimated/actual number of output rows
- **width:** average row size in bytes
- **loops:** how many times this node was executed

When `loops > 1`, the reported time and rows are **per loop**. Multiply to get
totals.

---

## 3. Scan Types

The planner chooses how to read table data. Understanding scan types is key.

### Sequential Scan (Seq Scan)

Reads every row in the table. Used when:
- No useful index exists
- The query needs most of the table
- The table is very small (fits in a few pages)

```
Seq Scan on orders  (cost=0.00..1.30 rows=30 width=48)
  Filter: (status = 'delivered')
  Rows Removed by Filter: 12
```

### Index Scan

Walks a B-tree (or other index) and fetches matching rows from the heap
one at a time. Used for highly selective queries:

```
Index Scan using orders_pkey on orders  (cost=0.15..8.17 rows=1 width=48)
  Index Cond: (id = 5)
```

### Index Only Scan

Answers the query entirely from the index (no heap access). Requires:
1. All needed columns are in the index (or `INCLUDE`)
2. The visibility map confirms the rows are visible

```
Index Only Scan using idx_cover on products  (cost=0.14..4.16 rows=1 width=24)
  Index Cond: (category_id = 2)
  Heap Fetches: 0    -- 0 means the visibility map was fully up to date
```

### Bitmap Scan

Two-phase approach:
1. **Bitmap Index Scan:** walk the index, build a bitmap of matching pages
2. **Bitmap Heap Scan:** fetch those pages in physical order

Used for moderate selectivity (too many rows for index scan, too few for
seq scan):

```
Bitmap Heap Scan on orders  (cost=4.18..12.51 rows=5 width=48)
  Recheck Cond: (customer_id = 3)
  ->  Bitmap Index Scan on idx_orders_cust  (cost=0.00..4.18 rows=5 width=0)
        Index Cond: (customer_id = 3)
```

PostgreSQL can also combine multiple bitmaps with **BitmapAnd** / **BitmapOr**
for complex WHERE clauses.

---

## 4. Join Strategies

| Strategy | How it works | Best when |
|----------|-------------|-----------|
| **Nested Loop** | For each outer row, scan inner | Small outer set, indexed inner |
| **Hash Join** | Build hash table from one input, probe with other | Medium/large inputs, equality joins |
| **Merge Join** | Walk sorted inputs in parallel | Inputs already sorted, large datasets |

### Nested Loop

```
Nested Loop  (cost=0.29..24.55 rows=3 width=72)
  ->  Seq Scan on categories c     -- outer
  ->  Index Scan on products p     -- inner (one scan per outer row)
        Index Cond: (category_id = c.id)
```

### Hash Join

```
Hash Join  (cost=1.38..2.65 rows=30 width=72)
  Hash Cond: (o.customer_id = c.id)
  ->  Seq Scan on orders o
  ->  Hash
        ->  Seq Scan on customers c
```

### Merge Join

```
Merge Join  (cost=0.56..45.12 rows=30 width=72)
  Merge Cond: (o.customer_id = c.id)
  ->  Index Scan using idx_orders_cust on orders o
  ->  Index Scan using customers_pkey on customers c
```

---

## 5. Other Important Plan Nodes

| Node | Purpose |
|------|---------|
| `Sort` | Sort rows (quicksort, top-N heapsort, or external sort) |
| `Incremental Sort` | Sort partially pre-sorted data |
| `Limit` | Stop after N rows |
| `Aggregate` | `GROUP BY`, `COUNT`, `SUM`, etc. |
| `HashAggregate` | Group using a hash table |
| `GroupAggregate` | Group on sorted input |
| `Materialize` | Cache inner results for re-scanning |
| `Memoize` | Cache parameterised inner results (PG14+) |
| `Append` | Union of multiple sub-plans (e.g., partitioned tables) |
| `SubPlan` | Correlated subquery (re-executed per outer row) |
| `InitPlan` | Uncorrelated subquery (executed once) |

### Sort methods

The `Sort` node reports which algorithm was used:

```
Sort Method: quicksort  Memory: 25kB      -- fits in memory
Sort Method: top-N heapsort  Memory: 25kB  -- used with LIMIT
Sort Method: external merge  Disk: 1024kB  -- spilled to disk
```

If a sort spills to disk, consider increasing `work_mem`:

```sql
SET work_mem = '256MB';
```

---

## 6. The Planner's Decision Process

The planner estimates costs using **statistics** collected by `ANALYZE`:

```sql
-- Update statistics for a table
ANALYZE products;

-- Update statistics for all tables
ANALYZE;
```

### Key statistics

PostgreSQL stores per-column statistics in `pg_statistic` (accessible via
`pg_stats`):

```sql
SELECT
    attname,
    n_distinct,     -- estimated number of distinct values
    most_common_vals,
    most_common_freqs,
    correlation     -- physical vs logical ordering (-1 to 1)
FROM pg_stats
WHERE tablename = 'orders' AND attname = 'status';
```

- **n_distinct:** how many unique values (negative = fraction of total rows)
- **most_common_vals / freqs:** the most frequent values and their frequencies
- **correlation:** how well the column's physical order matches its sorted
  order (affects index scan vs bitmap scan decision)

### Row estimation

The planner multiplies selectivity factors:

```
estimated_rows = total_rows × selectivity(condition_1) × selectivity(condition_2) × ...
```

When the estimate is far off from actual, the plan can be suboptimal. Common
causes:
- Stale statistics (run `ANALYZE`)
- Correlated columns the planner assumes are independent
- Complex expressions the planner cannot estimate well

---

## 7. Common Optimisation Patterns

### 7.1 Add the right index

The most common fix. See Module 07 for the full guide.

### 7.2 Avoid functions on indexed columns

```sql
-- BAD: prevents index use (unless you have an expression index)
SELECT * FROM orders WHERE DATE_TRUNC('month', placed_at) = '2024-06-01';

-- GOOD: range scan on the indexed column
SELECT * FROM orders
WHERE placed_at >= '2024-06-01' AND placed_at < '2024-07-01';
```

### 7.3 Use EXISTS instead of IN for large subqueries

```sql
-- Potentially slow (hashes entire subquery result)
SELECT * FROM customers
WHERE id IN (SELECT customer_id FROM orders WHERE total > 1000);

-- Often faster (stops at first match per outer row)
SELECT * FROM customers c
WHERE EXISTS (
    SELECT 1 FROM orders o
    WHERE o.customer_id = c.id AND o.total > 1000
);
```

### 7.4 Avoid SELECT *

Fetch only the columns you need. This enables:
- Index-only scans (if a covering index exists)
- Narrower rows → less I/O

### 7.5 Push filters down

The planner usually does this automatically, but CTEs prior to PostgreSQL 12
were always materialised. Since PG12, CTEs can be inlined:

```sql
-- PG12+: planner can push the WHERE into the CTE
WITH recent AS (
    SELECT * FROM orders WHERE placed_at > '2024-06-01'
)
SELECT * FROM recent WHERE customer_id = 5;
```

If you need to force materialisation (e.g., to avoid re-evaluation):

```sql
WITH recent AS MATERIALIZED (
    SELECT * FROM orders WHERE placed_at > '2024-06-01'
)
SELECT * FROM recent WHERE customer_id = 5;
```

### 7.6 Rewrite correlated subqueries as JOINs

```sql
-- Correlated subquery (SubPlan, re-executed per row)
SELECT name, (SELECT AVG(rating) FROM reviews r WHERE r.product_id = p.id)
FROM products p;

-- JOIN/GROUP BY (single pass)
SELECT p.name, AVG(r.rating)
FROM products p
LEFT JOIN reviews r ON r.product_id = p.id
GROUP BY p.id, p.name;
```

### 7.7 Use LIMIT with ORDER BY for top-N

```sql
-- The planner uses a top-N heapsort, much faster than a full sort
SELECT * FROM orders ORDER BY total DESC LIMIT 10;
```

---

## 8. Configuration Parameters That Affect Plans

| Parameter | Default | Effect |
|-----------|---------|--------|
| `work_mem` | `4MB` | Memory per sort/hash operation. Increase to avoid disk spills |
| `effective_cache_size` | `4GB` | Planner's estimate of OS + PostgreSQL cache. Higher → prefers index scans |
| `random_page_cost` | `4.0` | Cost of a random page read. Lower on SSDs (try `1.1`) |
| `seq_page_cost` | `1.0` | Cost of a sequential page read |
| `cpu_tuple_cost` | `0.01` | Cost of processing one row |
| `default_statistics_target` | `100` | Number of histogram buckets per column |

### SSD tuning

On SSDs, random reads are nearly as fast as sequential reads. Adjust:

```sql
SET random_page_cost = 1.1;
SET effective_io_concurrency = 200;
```

### Increasing statistics precision

For columns with many distinct values or skewed distributions:

```sql
ALTER TABLE orders ALTER COLUMN status SET STATISTICS 1000;
ANALYZE orders;
```

---

## 9. Practical Workflow for Optimising a Slow Query

1. **Get the plan:** `EXPLAIN (ANALYZE, BUFFERS) <query>`
2. **Find the bottleneck:** look for the node with the highest `actual time`
3. **Check row estimates:** are `rows=estimated` close to `rows=actual`?
   - Far off → run `ANALYZE`, check statistics
4. **Check scan types:** `Seq Scan` on a large table with a selective filter?
   - → Add an index
5. **Check for disk spills:** `Sort Method: external merge`?
   - → Increase `work_mem`
6. **Check for heap fetches:** `Index Only Scan` with many `Heap Fetches`?
   - → Run `VACUUM` to update the visibility map
7. **Iterate:** apply one change, re-run `EXPLAIN ANALYZE`, compare

---

## 10. pg_stat_statements -- Finding Slow Queries

The `pg_stat_statements` extension (enabled in our database) tracks execution
statistics for all SQL statements:

```sql
SELECT
    query,
    calls,
    mean_exec_time AS avg_ms,
    total_exec_time AS total_ms,
    rows
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 10;
```

This shows you which queries consume the most total time across all executions
-- the best candidates for optimisation.

```sql
-- Reset statistics
SELECT pg_stat_statements_reset();
```

---

## Summary

| Concept | Key takeaway |
|---------|-------------|
| `EXPLAIN` | Shows estimated plan without executing |
| `EXPLAIN ANALYZE` | Shows actual execution metrics |
| `BUFFERS` | Shows I/O detail (shared hits vs reads) |
| Seq Scan | Full table read -- fine for small tables or low selectivity |
| Index Scan | Fast for selective queries |
| Index Only Scan | Fastest -- avoids heap entirely |
| Bitmap Scan | Middle ground -- good for moderate selectivity |
| Nested Loop | Small outer × indexed inner |
| Hash Join | Equality joins, unordered |
| Merge Join | Pre-sorted inputs |
| `ANALYZE` | Updates planner statistics |
| `work_mem` | Controls sort/hash memory |
| `pg_stat_statements` | Finds slow queries in production |

---

## Further Reading

- [PostgreSQL 18 -- Using EXPLAIN](https://www.postgresql.org/docs/18/using-explain.html)
- [PostgreSQL 18 -- Planner Cost Constants](https://www.postgresql.org/docs/18/runtime-config-query.html#RUNTIME-CONFIG-QUERY-CONSTANTS)
- [PostgreSQL 18 -- Statistics Used by the Planner](https://www.postgresql.org/docs/18/planner-stats.html)
- [PostgreSQL 18 -- pg_stat_statements](https://www.postgresql.org/docs/18/pgstatstatements.html)
- [PostgreSQL 18 -- Performance Tips](https://www.postgresql.org/docs/18/performance-tips.html)
