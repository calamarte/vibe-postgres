-- =============================================================
-- Module 15 -- Maintenance and Monitoring: Exercises
-- =============================================================
-- Run as the `student` superuser against the course database.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: VACUUM basics
-- -------------------------------------------------------------
-- a) Check the current dead tuple count for all tables:
--      SELECT relname, n_live_tup, n_dead_tup,
--             last_vacuum, last_autovacuum
--      FROM pg_stat_user_tables
--      ORDER BY n_dead_tup DESC;
--
-- b) Generate some dead tuples:
--      UPDATE products SET stock = stock + 1;
--      UPDATE products SET stock = stock - 1;
--      DELETE FROM reviews WHERE id = 1;
--
-- c) Re-check n_dead_tup. It should have increased.
--
-- d) Run VACUUM VERBOSE on products:
--      VACUUM (VERBOSE) products;
--    Observe the output: pages, dead tuples removed, etc.
--
-- e) Re-check n_dead_tup for products. It should be 0 now.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: ANALYZE and planner statistics
-- -------------------------------------------------------------
-- a) Check when tables were last analyzed:
--      SELECT relname, last_analyze, last_autoanalyze,
--             n_mod_since_analyze
--      FROM pg_stat_user_tables
--      ORDER BY n_mod_since_analyze DESC;
--
-- b) Run ANALYZE on orders:
--      ANALYZE orders;
--
-- c) Verify the statistics were updated:
--      SELECT relname, last_analyze, n_mod_since_analyze
--      FROM pg_stat_user_tables
--      WHERE relname = 'orders';
--
-- d) Examine the planner's statistics for the orders.status
--    column:
--      SELECT tablename, attname, n_distinct, most_common_vals,
--             most_common_freqs
--      FROM pg_stats
--      WHERE tablename = 'orders' AND attname = 'status';
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: Table and index sizes
-- -------------------------------------------------------------
-- a) List all tables with their total size (table + indexes):
--      SELECT
--        c.relname,
--        pg_size_pretty(pg_total_relation_size(c.oid)) AS total,
--        pg_size_pretty(pg_relation_size(c.oid))       AS table_only,
--        pg_size_pretty(pg_indexes_size(c.oid))        AS indexes
--      FROM pg_class c
--      JOIN pg_namespace n ON n.oid = c.relnamespace
--      WHERE c.relkind = 'r' AND n.nspname = 'public'
--      ORDER BY pg_total_relation_size(c.oid) DESC;
--
-- b) What is the total database size?
--      SELECT pg_size_pretty(pg_database_size(current_database()));
--
-- c) List individual index sizes:
--      SELECT
--        indexrelname,
--        relname AS table_name,
--        pg_size_pretty(pg_relation_size(indexrelid)) AS size
--      FROM pg_stat_user_indexes
--      ORDER BY pg_relation_size(indexrelid) DESC;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 4: Find unused indexes
-- -------------------------------------------------------------
-- a) Query pg_stat_user_indexes to find indexes with zero
--    scans (exclude primary keys):
--      SELECT
--        schemaname,
--        relname      AS table_name,
--        indexrelname  AS index_name,
--        idx_scan,
--        pg_size_pretty(pg_relation_size(indexrelid)) AS size
--      FROM pg_stat_user_indexes
--      WHERE idx_scan = 0
--        AND indexrelname NOT LIKE '%_pkey'
--      ORDER BY pg_relation_size(indexrelid) DESC;
--
-- b) Note: in our small course database, some indexes may show
--    zero scans because we haven't run enough queries. In
--    production, review this after weeks of normal traffic.
--
-- c) For any truly unused index, what command would you use
--    to drop it safely? (Write it but don't execute.)
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: Cache hit ratio
-- -------------------------------------------------------------
-- a) Calculate the per-table cache hit ratio:
--      SELECT
--        relname,
--        heap_blks_hit,
--        heap_blks_read,
--        round(
--          100.0 * heap_blks_hit /
--          nullif(heap_blks_hit + heap_blks_read, 0), 1
--        ) AS hit_pct
--      FROM pg_statio_user_tables
--      WHERE heap_blks_hit + heap_blks_read > 0
--      ORDER BY hit_pct;
--
-- b) Calculate the database-wide cache hit ratio:
--      SELECT round(
--        100.0 * sum(heap_blks_hit) /
--        nullif(sum(heap_blks_hit) + sum(heap_blks_read), 0), 2
--      ) AS cache_hit_ratio
--      FROM pg_statio_user_tables;
--
-- c) A healthy OLTP system should have > 99%.
--    What could you do if the ratio is low?
--    (Answer as a comment: increase shared_buffers, add indexes,
--     reduce table bloat...)
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: pg_stat_activity -- live monitoring
-- -------------------------------------------------------------
-- a) View all current connections:
--      SELECT pid, usename, datname, state,
--             backend_type, query_start,
--             substr(query, 1, 60) AS query
--      FROM pg_stat_activity
--      ORDER BY state, query_start;
--
-- b) In a SECOND psql session, start a long transaction:
--      BEGIN;
--      SELECT pg_sleep(120);
--
--    In your first session, find it:
--      SELECT pid, state, wait_event_type, wait_event,
--             now() - query_start AS duration,
--             substr(query, 1, 60) AS query
--      FROM pg_stat_activity
--      WHERE state = 'active'
--        AND pid <> pg_backend_pid();
--
-- c) Cancel the sleeping query:
--      SELECT pg_cancel_backend(<pid from above>);
--
-- d) Verify it was cancelled:
--      SELECT pid, state FROM pg_stat_activity
--      WHERE pid = <same pid>;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 7: Transaction ID age
-- -------------------------------------------------------------
-- a) Check XID age for every table:
--      SELECT
--        c.oid::regclass     AS table_name,
--        age(c.relfrozenxid) AS xid_age
--      FROM pg_class c
--      WHERE c.relkind IN ('r', 'm')
--      ORDER BY age(c.relfrozenxid) DESC
--      LIMIT 10;
--
-- b) Check XID age for the database:
--      SELECT datname, age(datfrozenxid) AS xid_age
--      FROM pg_database
--      ORDER BY xid_age DESC;
--
-- c) How far are we from the autovacuum_freeze_max_age
--    threshold (default 200,000,000)?
--      SELECT
--        c.oid::regclass     AS table_name,
--        age(c.relfrozenxid) AS xid_age,
--        200000000 - age(c.relfrozenxid) AS remaining
--      FROM pg_class c
--      WHERE c.relkind = 'r'
--      ORDER BY xid_age DESC
--      LIMIT 5;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 8: pg_stat_statements -- top queries
-- -------------------------------------------------------------
-- a) Reset counters:
--      SELECT pg_stat_statements_reset();
--
-- b) Run a variety of queries:
--      SELECT count(*) FROM orders;
--      SELECT avg(price) FROM products WHERE category_id = 2;
--      SELECT c.first_name, sum(o.total)
--      FROM customers c JOIN orders o ON o.customer_id = c.id
--      GROUP BY c.first_name ORDER BY sum(o.total) DESC;
--
--      -- Run each query 3 times to build up stats
--
-- c) View top queries:
--      SELECT
--        substr(query, 1, 60) AS query,
--        calls,
--        round(total_exec_time::numeric, 2) AS total_ms,
--        round(mean_exec_time::numeric, 2)  AS avg_ms,
--        rows
--      FROM pg_stat_statements
--      WHERE dbid = (SELECT oid FROM pg_database
--                    WHERE datname = current_database())
--      ORDER BY total_exec_time DESC
--      LIMIT 5;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 9: Database health dashboard
-- -------------------------------------------------------------
-- Write a single query that produces a summary row for the
-- current database with:
--   database_name
--   total_size         (pg_size_pretty)
--   connections        (numbackends from pg_stat_database)
--   cache_hit_ratio    (from pg_statio_user_tables)
--   total_dead_tuples  (sum of n_dead_tup)
--   oldest_xid_age    (max age(relfrozenxid))
--   deadlocks          (from pg_stat_database)
--
-- Hint: use subqueries or CTEs for each metric.
-- -------------------------------------------------------------


-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1:
-- a)
SELECT relname, n_live_tup, n_dead_tup,
       last_vacuum, last_autovacuum
FROM pg_stat_user_tables
ORDER BY n_dead_tup DESC;

-- b)
UPDATE products SET stock = stock + 1;
UPDATE products SET stock = stock - 1;
DELETE FROM reviews WHERE id = 1;

-- c)
SELECT relname, n_live_tup, n_dead_tup
FROM pg_stat_user_tables
WHERE relname IN ('products', 'reviews')
ORDER BY n_dead_tup DESC;

-- d)
VACUUM (VERBOSE) products;

-- e)
SELECT relname, n_live_tup, n_dead_tup
FROM pg_stat_user_tables
WHERE relname = 'products';
-- n_dead_tup should now be 0.


-- Exercise 2:
-- a)
SELECT relname, last_analyze, last_autoanalyze,
       n_mod_since_analyze
FROM pg_stat_user_tables
ORDER BY n_mod_since_analyze DESC;

-- b)
ANALYZE orders;

-- c)
SELECT relname, last_analyze, n_mod_since_analyze
FROM pg_stat_user_tables
WHERE relname = 'orders';

-- d)
SELECT tablename, attname, n_distinct, most_common_vals,
       most_common_freqs
FROM pg_stats
WHERE tablename = 'orders' AND attname = 'status';


-- Exercise 3:
-- a)
SELECT
    c.relname,
    pg_size_pretty(pg_total_relation_size(c.oid)) AS total,
    pg_size_pretty(pg_relation_size(c.oid))       AS table_only,
    pg_size_pretty(pg_indexes_size(c.oid))        AS indexes
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE c.relkind = 'r' AND n.nspname = 'public'
ORDER BY pg_total_relation_size(c.oid) DESC;

-- b)
SELECT pg_size_pretty(pg_database_size(current_database()));

-- c)
SELECT
    indexrelname,
    relname AS table_name,
    pg_size_pretty(pg_relation_size(indexrelid)) AS size
FROM pg_stat_user_indexes
ORDER BY pg_relation_size(indexrelid) DESC;


-- Exercise 4:
-- a)
SELECT
    schemaname,
    relname      AS table_name,
    indexrelname  AS index_name,
    idx_scan,
    pg_size_pretty(pg_relation_size(indexrelid)) AS size
FROM pg_stat_user_indexes
WHERE idx_scan = 0
  AND indexrelname NOT LIKE '%_pkey'
ORDER BY pg_relation_size(indexrelid) DESC;

-- b)
-- In our small course database, some indexes may show zero scans simply
-- because we haven't exercised enough queries. In production, check this
-- view after weeks of normal traffic before deciding to drop indexes.

-- c)
-- To safely drop an unused index (example):
-- DROP INDEX CONCURRENTLY idx_some_unused_index;
-- CONCURRENTLY avoids locking the table during the drop.


-- Exercise 5:
-- a)
SELECT
    relname,
    heap_blks_hit,
    heap_blks_read,
    round(
        100.0 * heap_blks_hit /
        nullif(heap_blks_hit + heap_blks_read, 0), 1
    ) AS hit_pct
FROM pg_statio_user_tables
WHERE heap_blks_hit + heap_blks_read > 0
ORDER BY hit_pct;

-- b)
SELECT round(
    100.0 * sum(heap_blks_hit) /
    nullif(sum(heap_blks_hit) + sum(heap_blks_read), 0), 2
) AS cache_hit_ratio
FROM pg_statio_user_tables;

-- c)
-- If cache hit ratio is low (< 99% for OLTP):
--   - Increase shared_buffers (more data cached in PostgreSQL)
--   - Add or improve indexes (reduce heap reads)
--   - Run VACUUM to reduce table bloat (fewer pages to read)
--   - Increase effective_cache_size (helps planner choose index scans)
--   - Consider partitioning large tables


-- Exercise 6:
-- a)
SELECT pid, usename, datname, state,
       backend_type, query_start,
       substr(query, 1, 60) AS query
FROM pg_stat_activity
ORDER BY state, query_start;

-- b)
-- In a SECOND psql session:
--   BEGIN;
--   SELECT pg_sleep(120);
--
-- In the FIRST session, find it:
SELECT pid, state, wait_event_type, wait_event,
       now() - query_start AS duration,
       substr(query, 1, 60) AS query
FROM pg_stat_activity
WHERE state = 'active'
  AND pid <> pg_backend_pid();

-- c)
-- Replace <pid> with the actual pid from the query above:
-- SELECT pg_cancel_backend(<pid>);

-- d)
-- SELECT pid, state FROM pg_stat_activity WHERE pid = <pid>;
-- The state should have changed from 'active' to 'idle' or
-- the session will show an error from the cancelled query.


-- Exercise 7:
-- a)
SELECT
    c.oid::regclass     AS table_name,
    age(c.relfrozenxid) AS xid_age
FROM pg_class c
WHERE c.relkind IN ('r', 'm')
ORDER BY age(c.relfrozenxid) DESC
LIMIT 10;

-- b)
SELECT datname, age(datfrozenxid) AS xid_age
FROM pg_database
ORDER BY xid_age DESC;

-- c)
SELECT
    c.oid::regclass     AS table_name,
    age(c.relfrozenxid) AS xid_age,
    200000000 - age(c.relfrozenxid) AS remaining
FROM pg_class c
WHERE c.relkind = 'r'
ORDER BY xid_age DESC
LIMIT 5;


-- Exercise 8:
-- a)
SELECT pg_stat_statements_reset();

-- b)
SELECT count(*) FROM orders;
SELECT avg(price) FROM products WHERE category_id = 2;
SELECT c.first_name, sum(o.total)
FROM customers c JOIN orders o ON o.customer_id = c.id
GROUP BY c.first_name ORDER BY sum(o.total) DESC;
-- Run each query 3 times to build up stats.

-- c)
SELECT
    substr(query, 1, 60) AS query,
    calls,
    round(total_exec_time::numeric, 2) AS total_ms,
    round(mean_exec_time::numeric, 2)  AS avg_ms,
    rows
FROM pg_stat_statements
WHERE dbid = (SELECT oid FROM pg_database
              WHERE datname = current_database())
ORDER BY total_exec_time DESC
LIMIT 5;


-- Exercise 9:
SELECT
    current_database()                          AS database_name,
    pg_size_pretty(pg_database_size(current_database())) AS total_size,
    (SELECT numbackends
     FROM pg_stat_database
     WHERE datname = current_database())        AS connections,
    (SELECT round(
        100.0 * sum(heap_blks_hit) /
        nullif(sum(heap_blks_hit) + sum(heap_blks_read), 0), 2
     )
     FROM pg_statio_user_tables)                AS cache_hit_ratio,
    (SELECT sum(n_dead_tup)
     FROM pg_stat_user_tables)                  AS total_dead_tuples,
    (SELECT max(age(c.relfrozenxid))
     FROM pg_class c
     WHERE c.relkind = 'r')                     AS oldest_xid_age,
    (SELECT deadlocks
     FROM pg_stat_database
     WHERE datname = current_database())        AS deadlocks;

*/
