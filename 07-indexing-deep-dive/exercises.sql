-- =============================================================
-- Module 07 -- Indexing Deep Dive: Exercises
-- =============================================================
-- Work against the e-commerce sample database.
-- Write your query below each exercise description.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Discover existing indexes
-- -------------------------------------------------------------
-- List all indexes on the 'products' table using pg_indexes.
-- Return: indexname, indexdef.
-- Order by indexname.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: EXPLAIN a sequential scan
-- -------------------------------------------------------------
-- Run EXPLAIN (not EXPLAIN ANALYZE) on:
--   SELECT * FROM orders WHERE total > 1000;
-- Copy the plan as a comment below, then answer:
--   a) What scan type is used?
--   b) What is the estimated number of rows?
-- Then create an index that could help this query.
-- Run EXPLAIN again and note the difference.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: Expression index
-- -------------------------------------------------------------
-- Create an expression index so that case-insensitive product
-- name searches are fast:
--   SELECT * FROM products WHERE lower(name) = 'dune';
-- Write the CREATE INDEX statement, then the SELECT query.
-- Run EXPLAIN ANALYZE on the SELECT to confirm it uses the
-- index (paste the plan as a comment).
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 4: Partial index
-- -------------------------------------------------------------
-- Create a partial index on orders that only covers
-- non-delivered, non-cancelled orders (i.e., active orders).
-- Index the columns: customer_id, placed_at.
-- Then write a query that finds active orders for customer_id=1
-- and verify it uses the partial index with EXPLAIN.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: Covering index (INCLUDE)
-- -------------------------------------------------------------
-- Create a covering index on products that:
--   - Has category_id as the search key
--   - Includes name and price as payload
-- Then write a query:
--   SELECT name, price FROM products WHERE category_id = 2;
-- Run EXPLAIN ANALYZE and verify you get an "Index Only Scan".
-- (Note: you may need to run VACUUM products first to update
-- the visibility map.)
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: GIN index on JSONB
-- -------------------------------------------------------------
-- The sample database already has a GIN index on
-- products.metadata with jsonb_path_ops.
-- Write a query using the @> operator to find products where
-- metadata contains {"brand": "Sony"}.
-- Run EXPLAIN ANALYZE and confirm the GIN index is used.
-- Return: name, price.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 7: Multicolumn index column order
-- -------------------------------------------------------------
-- Create a multicolumn B-tree index on orders:
--   (customer_id, status, placed_at)
--
-- Then run EXPLAIN ANALYZE on EACH of these queries and note
-- which ones use the index:
--   a) SELECT * FROM orders WHERE customer_id = 3;
--   b) SELECT * FROM orders WHERE customer_id = 3 AND status = 'delivered';
--   c) SELECT * FROM orders WHERE status = 'delivered';
--   d) SELECT * FROM orders WHERE customer_id = 3 ORDER BY placed_at;
-- Write the CREATE INDEX and all four queries below.
-- Comment on which used the index and why.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 8: Bitmap scan -- combining indexes
-- -------------------------------------------------------------
-- Write a query that is likely to produce a Bitmap Scan by
-- combining two conditions that use different indexes:
--   SELECT * FROM orders
--   WHERE customer_id = 5 OR status = 'pending';
-- You may need to create an index on status first.
-- Run EXPLAIN ANALYZE and look for "BitmapOr" in the plan.
-- Paste the plan as a comment.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 9: Index usage statistics
-- -------------------------------------------------------------
-- Query pg_stat_user_indexes to find:
--   a) The 5 most-used indexes (by idx_scan count)
--   b) Any indexes that have never been used (idx_scan = 0)
-- Exclude indexes on system-generated columns (like pg_toast).
-- Return: tablename (relname), indexrelname, idx_scan,
--   idx_tup_read.
-- Order part a) by idx_scan DESC.
-- Order part b) by indexrelname.
-- -------------------------------------------------------------

-- Part a)



-- Part b)




-- -------------------------------------------------------------
-- Exercise 10: Index size analysis
-- -------------------------------------------------------------
-- Write a query that shows each table alongside:
--   - table_size (pg_relation_size of the table)
--   - indexes_size (pg_indexes_size)
--   - total_size (pg_total_relation_size)
-- Use pg_size_pretty for human-readable output.
-- Only show user tables (schemaname = 'public').
-- Order by total_size DESC (use the raw byte value for sorting).
-- Return: tablename, table_size, indexes_size, total_size.
-- -------------------------------------------------------------



-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1:
SELECT indexname, indexdef
FROM pg_indexes
WHERE tablename = 'products'
ORDER BY indexname;


-- Exercise 2:
EXPLAIN SELECT * FROM orders WHERE total > 1000;
-- (Paste the plan as a comment after running)
-- a) Likely a Seq Scan on a small table
-- b) Check "rows=" in the output

-- Create an index to help:
CREATE INDEX idx_orders_total ON orders(total);

-- Run EXPLAIN again:
EXPLAIN SELECT * FROM orders WHERE total > 1000;
-- On a small table, the planner may still choose Seq Scan


-- Exercise 3:
CREATE INDEX idx_products_lower_name ON products(lower(name));

SELECT * FROM products WHERE lower(name) = 'dune';

EXPLAIN ANALYZE SELECT * FROM products WHERE lower(name) = 'dune';
-- (Paste the plan as a comment after running)


-- Exercise 4:
CREATE INDEX idx_orders_active
    ON orders(customer_id, placed_at)
    WHERE status NOT IN ('delivered', 'cancelled');

SELECT *
FROM orders
WHERE customer_id = 1
  AND status NOT IN ('delivered', 'cancelled');

EXPLAIN SELECT *
FROM orders
WHERE customer_id = 1
  AND status NOT IN ('delivered', 'cancelled');
-- Should show an Index Scan using idx_orders_active


-- Exercise 5:
CREATE INDEX idx_products_category_cover
    ON products(category_id) INCLUDE (name, price);

VACUUM products;

EXPLAIN ANALYZE
SELECT name, price FROM products WHERE category_id = 2;
-- Should show "Index Only Scan"


-- Exercise 6:
EXPLAIN ANALYZE
SELECT name, price
FROM products
WHERE metadata @> '{"brand": "Sony"}';
-- Should show a Bitmap Index Scan on idx_products_metadata


-- Exercise 7:
CREATE INDEX idx_orders_multi
    ON orders(customer_id, status, placed_at);

-- a) Uses the index (leading column match):
EXPLAIN ANALYZE SELECT * FROM orders WHERE customer_id = 3;

-- b) Uses the index (first two columns match):
EXPLAIN ANALYZE SELECT * FROM orders WHERE customer_id = 3 AND status = 'delivered';

-- c) Does NOT use the index (skips leading column):
EXPLAIN ANALYZE SELECT * FROM orders WHERE status = 'delivered';

-- d) Uses the index (leading column + sort on third):
EXPLAIN ANALYZE SELECT * FROM orders WHERE customer_id = 3 ORDER BY placed_at;


-- Exercise 8:
CREATE INDEX idx_orders_status ON orders(status);

EXPLAIN ANALYZE
SELECT * FROM orders
WHERE customer_id = 5 OR status = 'pending';
-- Should show BitmapOr combining two Bitmap Index Scans
-- (Paste the plan as a comment after running)


-- Exercise 9:

-- Part a)
SELECT relname       AS tablename,
       indexrelname,
       idx_scan,
       idx_tup_read
FROM pg_stat_user_indexes
ORDER BY idx_scan DESC
LIMIT 5;

-- Part b)
SELECT relname       AS tablename,
       indexrelname,
       idx_scan,
       idx_tup_read
FROM pg_stat_user_indexes
WHERE idx_scan = 0
ORDER BY indexrelname;


-- Exercise 10:
SELECT relname                                               AS tablename,
       pg_size_pretty(pg_relation_size(relid))               AS table_size,
       pg_size_pretty(pg_indexes_size(relid))                AS indexes_size,
       pg_size_pretty(pg_total_relation_size(relid))         AS total_size
FROM pg_stat_user_tables
WHERE schemaname = 'public'
ORDER BY pg_total_relation_size(relid) DESC;

*/
