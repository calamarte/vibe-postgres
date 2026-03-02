-- =============================================================
-- Module 08 -- Query Optimization: Exercises
-- =============================================================
-- Work against the e-commerce sample database.
-- For exercises that ask for EXPLAIN output, run the command
-- and paste the plan as a SQL comment below.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Read an EXPLAIN plan
-- -------------------------------------------------------------
-- Run:
--   EXPLAIN ANALYZE
--   SELECT * FROM products WHERE price > 100;
-- Paste the plan below as a comment and answer:
--   a) What scan type was used?
--   b) How many rows were estimated vs actual?
--   c) What was the execution time?
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: Force an index scan
-- -------------------------------------------------------------
-- Create a B-tree index on products(price).
-- Then run EXPLAIN ANALYZE again on:
--   SELECT * FROM products WHERE price > 100;
-- Did the planner use the index? Why or why not?
-- (Hint: on a table with only 20 rows, the planner may prefer
-- a sequential scan regardless.)
-- Now try a more selective query:
--   SELECT * FROM products WHERE price > 2000;
-- Compare the plans.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: Identify a bad row estimate
-- -------------------------------------------------------------
-- Run EXPLAIN ANALYZE on:
--   SELECT * FROM orders WHERE status = 'pending';
-- Compare estimated rows vs actual rows.
-- Then run ANALYZE on the orders table and repeat.
-- Did the estimate improve?
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 4: JOIN strategies
-- -------------------------------------------------------------
-- Run EXPLAIN ANALYZE on:
--   SELECT c.first_name, c.last_name, o.total
--   FROM customers c
--   JOIN orders o ON o.customer_id = c.id
--   WHERE o.status = 'delivered'
--   ORDER BY o.total DESC;
-- Answer:
--   a) What join strategy was used?
--   b) How was the ORDER BY satisfied (sort node? index?)?
--   c) Which was the outer and which the inner relation?
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: Avoid function on indexed column
-- -------------------------------------------------------------
-- Compare these two queries using EXPLAIN ANALYZE:
--
-- Version A (function on column):
--   SELECT * FROM orders
--   WHERE EXTRACT(MONTH FROM placed_at) = 6;
--
-- Version B (range condition):
--   SELECT * FROM orders
--   WHERE placed_at >= '2024-06-01' AND placed_at < '2024-07-01';
--
-- Create an index on orders(placed_at) if one doesn't exist.
-- Which version can use the index? Paste both plans.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: EXISTS vs IN
-- -------------------------------------------------------------
-- Compare:
--
-- Version A (IN):
--   SELECT * FROM customers
--   WHERE id IN (SELECT customer_id FROM orders WHERE total > 1000);
--
-- Version B (EXISTS):
--   SELECT * FROM customers c
--   WHERE EXISTS (
--       SELECT 1 FROM orders o
--       WHERE o.customer_id = c.id AND o.total > 1000
--   );
--
-- Run EXPLAIN ANALYZE on both. Compare the plans and execution
-- times. Are they the same or different?
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 7: Index-only scan
-- -------------------------------------------------------------
-- Create a covering index on orders:
--   CREATE INDEX idx_orders_cover
--       ON orders(customer_id) INCLUDE (total, status);
-- Then run VACUUM orders; (to update visibility map).
-- Run EXPLAIN ANALYZE on:
--   SELECT customer_id, total, status
--   FROM orders WHERE customer_id = 5;
-- Verify you see "Index Only Scan" with "Heap Fetches: 0".
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 8: Optimise a slow query
-- -------------------------------------------------------------
-- Optimise this query step by step:
--
--   SELECT p.name, c.name AS category, AVG(r.rating) AS avg_rating
--   FROM products p
--   JOIN categories c ON c.id = p.category_id
--   JOIN reviews r ON r.product_id = p.id
--   GROUP BY p.id, p.name, c.name
--   ORDER BY avg_rating DESC;
--
-- Steps:
--   1. Run EXPLAIN ANALYZE and paste the plan.
--   2. Identify the most expensive node.
--   3. Create any helpful index(es).
--   4. Run EXPLAIN ANALYZE again and compare.
-- Write all SQL statements and paste plans as comments.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 9: pg_stat_statements
-- -------------------------------------------------------------
-- Query pg_stat_statements to find the top 5 queries by total
-- execution time.
-- Return: query (truncated to first 80 chars), calls,
--   mean_exec_time (rounded to 2 decimals, aliased as avg_ms),
--   total_exec_time (rounded to 2 decimals, aliased as total_ms).
-- Order by total_ms DESC.
-- Limit to 5 rows.
-- Note: this extension was enabled in our docker-compose setup.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 10: Check table statistics
-- -------------------------------------------------------------
-- Query pg_stats to find, for the orders.status column:
--   - n_distinct (number of distinct values)
--   - most_common_vals
--   - most_common_freqs
--   - correlation (how well physical order matches sorted order)
-- Then do the same for orders.placed_at and compare
-- the correlation values.
-- Which column has a higher correlation with physical order?
-- What does that mean for index scan effectiveness?
-- -------------------------------------------------------------



-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1:
EXPLAIN ANALYZE
SELECT * FROM products WHERE price > 100;
-- a) Likely Seq Scan (small table)
-- b) Compare "rows=..." estimated vs "rows=..." actual
-- c) Check "Execution Time:" at the bottom of the plan


-- Exercise 2:
CREATE INDEX idx_products_price ON products(price);

EXPLAIN ANALYZE
SELECT * FROM products WHERE price > 100;
-- On 20 rows the planner may still prefer Seq Scan

EXPLAIN ANALYZE
SELECT * FROM products WHERE price > 2000;
-- More selective — planner may choose Index Scan


-- Exercise 3:
EXPLAIN ANALYZE
SELECT * FROM orders WHERE status = 'pending';
-- Compare estimated rows vs actual rows

ANALYZE orders;

EXPLAIN ANALYZE
SELECT * FROM orders WHERE status = 'pending';
-- After ANALYZE, estimates should be more accurate


-- Exercise 4:
EXPLAIN ANALYZE
SELECT c.first_name, c.last_name, o.total
FROM customers c
JOIN orders o ON o.customer_id = c.id
WHERE o.status = 'delivered'
ORDER BY o.total DESC;
-- a) Likely Hash Join or Nested Loop (small tables)
-- b) ORDER BY satisfied via Sort node
-- c) Outer/inner depend on the chosen join strategy


-- Exercise 5:
CREATE INDEX IF NOT EXISTS idx_orders_placed_at ON orders(placed_at);

-- Version A (function on column — cannot use index):
EXPLAIN ANALYZE
SELECT * FROM orders
WHERE EXTRACT(MONTH FROM placed_at) = 6;

-- Version B (range condition — can use index):
EXPLAIN ANALYZE
SELECT * FROM orders
WHERE placed_at >= '2024-06-01' AND placed_at < '2024-07-01';
-- Version B can use the B-tree index; Version A requires Seq Scan


-- Exercise 6:
-- Version A (IN):
EXPLAIN ANALYZE
SELECT * FROM customers
WHERE id IN (SELECT customer_id FROM orders WHERE total > 1000);

-- Version B (EXISTS):
EXPLAIN ANALYZE
SELECT * FROM customers c
WHERE EXISTS (
    SELECT 1 FROM orders o
    WHERE o.customer_id = c.id AND o.total > 1000
);
-- In modern PostgreSQL, both are typically optimized to the same
-- plan (Semi Join). Execution times should be very similar.


-- Exercise 7:
CREATE INDEX idx_orders_cover
    ON orders(customer_id) INCLUDE (total, status);

VACUUM orders;

EXPLAIN ANALYZE
SELECT customer_id, total, status
FROM orders WHERE customer_id = 5;
-- Should show "Index Only Scan" with "Heap Fetches: 0"


-- Exercise 8:
-- Step 1: Run initial EXPLAIN ANALYZE
EXPLAIN ANALYZE
SELECT p.name, c.name AS category, AVG(r.rating) AS avg_rating
FROM products p
JOIN categories c ON c.id = p.category_id
JOIN reviews r ON r.product_id = p.id
GROUP BY p.id, p.name, c.name
ORDER BY avg_rating DESC;

-- Step 2: The most expensive node is likely the join on reviews
-- Step 3: Create an index on reviews(product_id):
CREATE INDEX idx_reviews_product_id ON reviews(product_id);

-- Step 4: Run again:
EXPLAIN ANALYZE
SELECT p.name, c.name AS category, AVG(r.rating) AS avg_rating
FROM products p
JOIN categories c ON c.id = p.category_id
JOIN reviews r ON r.product_id = p.id
GROUP BY p.id, p.name, c.name
ORDER BY avg_rating DESC;
-- The reviews join should now use an index scan


-- Exercise 9:
SELECT LEFT(query, 80)                        AS query,
       calls,
       ROUND(mean_exec_time::numeric, 2)      AS avg_ms,
       ROUND(total_exec_time::numeric, 2)     AS total_ms
FROM pg_stat_statements
ORDER BY total_ms DESC
LIMIT 5;


-- Exercise 10:
-- Status column:
SELECT attname,
       n_distinct,
       most_common_vals,
       most_common_freqs,
       correlation
FROM pg_stats
WHERE tablename = 'orders'
  AND attname = 'status';

-- Placed_at column:
SELECT attname,
       n_distinct,
       most_common_vals,
       most_common_freqs,
       correlation
FROM pg_stats
WHERE tablename = 'orders'
  AND attname = 'placed_at';

-- placed_at likely has a correlation close to 1.0 (rows inserted
-- in chronological order), while status has lower correlation.
-- Higher correlation means index scans are more efficient because
-- logically adjacent rows are also physically adjacent on disk,
-- reducing random I/O.

*/
