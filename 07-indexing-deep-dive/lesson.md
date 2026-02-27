# Module 07 -- Indexing Deep Dive

Indexes are the single most impactful tool for query performance. But using them
well requires understanding how each type works, what operators they support, and
when they help -- or hurt.

> **Reference:** <https://www.postgresql.org/docs/18/indexes.html>

---

## 1. Index Types at a Glance

| Type | Best for | Operators | Ordered? | Notes |
|------|----------|-----------|----------|-------|
| **B-tree** | Equality, range, sorting | `<` `<=` `=` `>=` `>` | Yes | Default; most common |
| **Hash** | Equality only | `=` | No | Rarely needed |
| **GIN** | Multi-value (arrays, JSONB, FTS) | `@>` `&&` `?` `@@` | No | Inverted index |
| **GiST** | Spatial, ranges, FTS | `&&` `@>` `<@` `<<` `<->` | No | Generalised search tree |
| **SP-GiST** | Spatial partitioned data | `<<` `>>` `@>` | No | Quad-trees, k-d trees, tries |
| **BRIN** | Large tables, physically ordered data | `<` `<=` `=` `>=` `>` | No | Tiny index, block-range summary |

---

## 2. B-tree Indexes (Default)

Created automatically for `PRIMARY KEY` and `UNIQUE` constraints. The most
versatile index type.

```sql
CREATE INDEX idx_orders_placed ON orders(placed_at);
```

### What B-tree supports

- Equality: `WHERE status = 'delivered'`
- Range: `WHERE price BETWEEN 100 AND 500`
- Sorting: `ORDER BY placed_at DESC` (can avoid an explicit sort)
- `IS NULL` / `IS NOT NULL`
- Pattern matching with left-anchored `LIKE`: `WHERE name LIKE 'Mac%'`
- `IN` lists

### Multicolumn B-tree indexes

```sql
CREATE INDEX idx_orders_cust_date ON orders(customer_id, placed_at);
```

The **leftmost prefix rule**: this index is used for queries that filter on
`customer_id` alone, or on both `customer_id` AND `placed_at`. It is **not**
used for queries that only filter on `placed_at`.

```sql
-- Uses the index (leading column present)
SELECT * FROM orders WHERE customer_id = 5;
SELECT * FROM orders WHERE customer_id = 5 AND placed_at > '2024-06-01';

-- Does NOT use the index (leading column missing)
SELECT * FROM orders WHERE placed_at > '2024-06-01';
```

### B-tree and ORDER BY

A B-tree can supply rows in sorted order, eliminating the need for an explicit
sort step:

```sql
CREATE INDEX idx_products_price ON products(price);

-- This query can use the index to avoid sorting:
SELECT name, price FROM products ORDER BY price LIMIT 10;
```

Each column in a B-tree can be `ASC` or `DESC`, with `NULLS FIRST` or
`NULLS LAST`:

```sql
CREATE INDEX idx_orders_total_desc ON orders(total DESC NULLS LAST);
```

---

## 3. Hash Indexes

Only support equality (`=`). Slightly faster than B-tree for pure equality
lookups, but cannot support range queries or sorting.

```sql
CREATE INDEX idx_customers_email_hash ON customers USING HASH(email);

-- This uses the hash index:
SELECT * FROM customers WHERE email = 'alice@example.com';

-- This CANNOT use it:
SELECT * FROM customers WHERE email LIKE 'alice%';
```

Since PostgreSQL 10, hash indexes are WAL-logged and crash-safe. Before that
they were considered unsafe.

---

## 4. GIN Indexes (Generalised Inverted Index)

GIN builds an **inverted index**: for each distinct element (array element, JSON
key, lexeme), it stores a list of rows that contain it. This makes it very
efficient for "does this row contain X?" queries.

### Arrays

```sql
CREATE INDEX idx_products_tags ON products USING GIN(tags);

-- Containment: products with both 'laptop' and 'business'
SELECT * FROM products WHERE tags @> ARRAY['laptop','business'];

-- Overlap: products with 'laptop' OR 'phone'
SELECT * FROM products WHERE tags && ARRAY['laptop','phone'];
```

### JSONB

```sql
-- Default operator class (jsonb_ops)
CREATE INDEX idx_metadata ON products USING GIN(metadata);
-- Supports: @>, ?, ?|, ?&, @?, @@

-- Path operator class (smaller, faster for containment)
CREATE INDEX idx_metadata_path ON products USING GIN(metadata jsonb_path_ops);
-- Supports only: @>, @?, @@
```

### Full-text search

```sql
CREATE INDEX idx_search ON products USING GIN(search_vec);
-- Supports: @@
```

### GIN trade-offs

| Aspect | Characteristic |
|--------|---------------|
| Build speed | Slow (must index every element) |
| Query speed | Fast for containment/overlap |
| Update speed | Slow (but `fastupdate` batches help) |
| Index size | Large |

The `fastupdate` storage parameter (on by default) batches index updates into a
pending list, making writes faster at the cost of slightly slower reads while
the list is being processed.

---

## 5. GiST Indexes (Generalised Search Tree)

GiST is a framework for building balanced tree indexes over non-sortable data.
Most commonly used for:

- **Range types** (overlap, containment)
- **Geometric types** (nearest-neighbour)
- **Full-text search** (as an alternative to GIN)

```sql
-- Range overlap queries
CREATE INDEX idx_bookings ON room_bookings USING GIST(booked_at);

-- Nearest-neighbour search (with distance operator)
SELECT * FROM places ORDER BY location <-> point '(40.7, -74.0)' LIMIT 5;
```

### Exclusion constraints (GiST killer feature)

```sql
CREATE EXTENSION IF NOT EXISTS btree_gist;

-- Prevent overlapping bookings for the same room
ALTER TABLE room_bookings
    ADD CONSTRAINT no_overlap
    EXCLUDE USING GIST (room_id WITH =, booked_at WITH &&);
```

### GiST vs GIN for full-text search

| Feature | GIN | GiST |
|---------|-----|------|
| Build speed | Slower | Faster |
| Query speed | **Faster** | Slower |
| Update cost | Higher | Lower |
| Index size | Larger | Smaller |
| Best for | Read-heavy FTS | Rarely-read, write-heavy FTS |

---

## 6. SP-GiST Indexes

Space-Partitioned GiST supports non-balanced data structures like quad-trees,
k-d trees, and radix trees. Useful for data that has a natural partitioning
structure.

```sql
-- Radix tree for text (efficient for prefix lookups)
CREATE INDEX idx_url ON web_pages USING SPGIST(url);

-- Range data (non-overlapping)
CREATE INDEX idx_range ON events USING SPGIST(time_range);
```

---

## 7. BRIN Indexes (Block Range Index)

BRIN stores summary information (min/max values) for each range of physical
table blocks. Extremely small and efficient for **naturally ordered data**.

```sql
-- Orders are inserted roughly in chronological order
-- A BRIN index on placed_at will be tiny and effective
CREATE INDEX idx_orders_placed_brin ON orders USING BRIN(placed_at);
```

### When BRIN works

BRIN is effective when column values correlate with physical row order. For
example, if `placed_at` always increases as rows are inserted, each block range
will have a tight min/max range and the index can efficiently skip irrelevant
blocks.

### BRIN vs B-tree

| Feature | B-tree | BRIN |
|---------|--------|------|
| Index size | Large | Tiny (orders of magnitude smaller) |
| Query speed | Faster | Slower (but still much faster than seq scan) |
| Column requirement | Any column | Best for physically ordered columns |
| Update cost | Moderate | Very low |

---

## 8. Expression Indexes (Indexes on Expressions)

An index column can be a computed expression, not just a plain column:

```sql
-- Case-insensitive search on product names
CREATE INDEX idx_products_name_lower ON products(lower(name));

-- This query uses the index:
SELECT * FROM products WHERE lower(name) = 'macbook pro 16"';
```

The query's `WHERE` clause must match the indexed expression exactly.

### Common uses

```sql
-- Index on JSONB key (more efficient than GIN for specific keys)
CREATE INDEX idx_brand ON products ((metadata ->> 'brand'));

SELECT * FROM products WHERE metadata ->> 'brand' = 'Apple';

-- Index on date part of a timestamp
CREATE INDEX idx_orders_month ON orders (DATE_TRUNC('month', placed_at));

-- Unique constraint on expression
CREATE UNIQUE INDEX idx_email_lower ON customers (lower(email));
```

**Trade-off:** expression indexes are expensive to maintain (the expression is
recomputed on every INSERT/UPDATE), but make queries very fast.

---

## 9. Partial Indexes

A partial index covers only rows matching a `WHERE` predicate. This produces a
**smaller, faster, more focused index**.

```sql
-- Only index non-cancelled orders (the ones we query most)
CREATE INDEX idx_orders_active ON orders(customer_id, placed_at)
    WHERE status <> 'cancelled';

-- Index on pending orders only
CREATE INDEX idx_orders_pending ON orders(placed_at)
    WHERE status = 'pending';
```

### Query planner requirements

The query's `WHERE` clause must **imply** the index predicate for the planner
to use it:

```sql
-- Uses idx_orders_pending (WHERE clause matches predicate)
SELECT * FROM orders WHERE status = 'pending' AND placed_at > '2024-07-01';

-- Does NOT use idx_orders_pending (no status filter)
SELECT * FROM orders WHERE placed_at > '2024-07-01';
```

### Unique partial indexes

Enforce uniqueness only for a subset of rows:

```sql
-- Each customer can have at most one pending order
CREATE UNIQUE INDEX idx_one_pending_per_customer
    ON orders(customer_id) WHERE status = 'pending';
```

---

## 10. Covering Indexes (INCLUDE)

A **covering index** stores additional columns as payload, enabling
**index-only scans** where PostgreSQL can answer the query entirely from the
index without visiting the table heap.

```sql
-- Standard index: query must visit table to get 'name'
CREATE INDEX idx_products_cat ON products(category_id);

-- Covering index: includes 'name' and 'price' as payload
CREATE INDEX idx_products_cat_cover ON products(category_id)
    INCLUDE (name, price);

-- This query can use an index-only scan:
SELECT name, price FROM products WHERE category_id = 2;
```

### INCLUDE vs multicolumn index

```sql
-- Multicolumn: all columns are searchable keys
CREATE INDEX idx_a ON t(a, b);

-- Covering: only 'a' is a search key; 'b' is just payload
CREATE INDEX idx_b ON t(a) INCLUDE (b);
```

The `INCLUDE` approach is better when:
- You only filter/sort on the key columns
- You just need extra columns returned without heap access
- You want to keep the B-tree smaller (included columns are not in upper tree
  levels)

### INCLUDE with unique constraints

```sql
-- Unique on (order_id, product_id), but also store quantity
CREATE UNIQUE INDEX idx_oi_unique ON order_items(order_id, product_id)
    INCLUDE (quantity);
```

Uniqueness applies only to the key columns, not the included columns.

### Index-only scans and the visibility map

Index-only scans depend on the **visibility map** -- a bitmap that tracks which
heap pages have rows visible to all transactions. If a page is recently updated,
the visibility bit is not set and PostgreSQL must still visit the heap to check
visibility.

Regular `VACUUM` keeps the visibility map up to date, which is essential for
index-only scan effectiveness.

---

## 11. Combining Multiple Indexes (Bitmap Scans)

When a single index cannot satisfy a complex `WHERE` clause, PostgreSQL can
combine multiple indexes using **bitmap scans**:

```sql
-- Assume separate indexes on customer_id and status
SELECT * FROM orders WHERE customer_id = 5 OR status = 'pending';
```

PostgreSQL can:
1. Scan the `customer_id` index → bitmap of matching rows
2. Scan the `status` index → bitmap of matching rows
3. OR the bitmaps together
4. Fetch matching rows from the table

This also works with AND (bitmap intersection). The planner decides
automatically whether to use bitmap scans.

---

## 12. Examining Index Usage

### EXPLAIN shows the plan

```sql
EXPLAIN SELECT * FROM products WHERE category_id = 2;
```

```
 Index Scan using products_pkey on products  (cost=0.15..8.17 rows=3 width=200)
   Index Cond: (category_id = 2)
```

### EXPLAIN ANALYZE shows actual execution

```sql
EXPLAIN ANALYZE SELECT * FROM products WHERE category_id = 2;
```

```
 Index Scan using products_pkey on products
   (cost=0.15..8.17 rows=3 width=200)
   (actual time=0.020..0.025 rows=3 loops=1)
   Index Cond: (category_id = 2)
 Planning Time: 0.100 ms
 Execution Time: 0.050 ms
```

### Scan types to look for

| Scan type | Meaning | Good? |
|-----------|---------|-------|
| `Seq Scan` | Full table scan, row by row | Bad for selective queries |
| `Index Scan` | Walk the index, fetch rows from heap | Good |
| `Index Only Scan` | Answer from index alone (no heap) | Best |
| `Bitmap Index Scan` + `Bitmap Heap Scan` | Combine index results, batch heap access | Good for moderate selectivity |

### Check if your indexes are being used

```sql
SELECT
    indexrelname AS index_name,
    idx_scan     AS times_used,
    idx_tup_read AS tuples_read,
    idx_tup_fetch AS tuples_fetched
FROM pg_stat_user_indexes
WHERE schemaname = 'public'
ORDER BY idx_scan DESC;
```

**Rule of thumb:** if an index has `idx_scan = 0` over a meaningful time period,
it is dead weight and should be dropped.

---

## Summary: Choosing the Right Index

| Scenario | Index type |
|----------|-----------|
| Most queries (equality, range, sort) | **B-tree** |
| Exact equality only | Hash (marginal benefit over B-tree) |
| Arrays: containment, overlap | **GIN** |
| JSONB: containment, key existence | **GIN** (`jsonb_ops` or `jsonb_path_ops`) |
| Full-text search | **GIN** (preferred) or GiST |
| Range overlap, adjacency | **GiST** |
| Exclusion constraints | **GiST** (with `btree_gist`) |
| Nearest-neighbour / spatial | **GiST** or SP-GiST |
| Large table, naturally ordered column | **BRIN** |
| Computed values (e.g., `lower(name)`) | Expression index (any type) |
| Subset of rows frequently queried | Partial index |
| Avoid heap access for specific columns | Covering index (`INCLUDE`) |

---

## Further Reading

- [PostgreSQL 18 -- Index Types](https://www.postgresql.org/docs/18/indexes-types.html)
- [PostgreSQL 18 -- Multicolumn Indexes](https://www.postgresql.org/docs/18/indexes-multicolumn.html)
- [PostgreSQL 18 -- Expression Indexes](https://www.postgresql.org/docs/18/indexes-expressional.html)
- [PostgreSQL 18 -- Partial Indexes](https://www.postgresql.org/docs/18/indexes-partial.html)
- [PostgreSQL 18 -- Index-Only Scans and Covering Indexes](https://www.postgresql.org/docs/18/indexes-index-only-scans.html)
- [PostgreSQL 18 -- Examining Index Usage](https://www.postgresql.org/docs/18/indexes-examine.html)
