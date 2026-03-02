-- =============================================================
-- Module 13 -- Server Configuration: Exercises
-- =============================================================
-- Connect as the `student` user (superuser in our Docker setup).
-- Most exercises use SHOW, pg_settings, or ALTER SYSTEM.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Explore current settings
-- -------------------------------------------------------------
-- a) Show the current values of these key parameters:
--      shared_buffers, work_mem, maintenance_work_mem,
--      effective_cache_size, max_connections
--    Use SHOW for each, or a single query against pg_settings.
--
-- b) Write a query against pg_settings that returns:
--      name, setting, unit, context, source
--    for all parameters whose source is NOT 'default'
--    (i.e., parameters that have been customized).
--    Order by name.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: Understand parameter contexts
-- -------------------------------------------------------------
-- a) Query pg_settings to find all parameters with
--    context = 'postmaster' (require restart).
--    How many are there?
--
-- b) Among them, find: shared_buffers, max_connections,
--    wal_level.  What are their current values?
--
-- c) Try to change max_connections with SET:
--      SET max_connections = 200;
--    What error do you get?
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: Session-level work_mem tuning
-- -------------------------------------------------------------
-- a) Show the current work_mem:
--      SHOW work_mem;
--
-- b) Run an EXPLAIN ANALYZE on a sort-heavy query:
--      EXPLAIN (ANALYZE, BUFFERS)
--      SELECT * FROM orders ORDER BY total DESC;
--
-- c) Increase work_mem for this session:
--      SET work_mem = '64MB';
--
-- d) Re-run the same EXPLAIN ANALYZE. Compare Sort Method
--    (quicksort vs external merge) and execution time.
--
-- e) Reset:
--      RESET work_mem;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 4: Detecting temp file usage
-- -------------------------------------------------------------
-- a) Enable temp file logging:
--      SET log_temp_files = 0;
--
-- b) Lower work_mem drastically:
--      SET work_mem = '64kB';
--
-- c) Run a query that forces a disk sort:
--      SELECT r.*, p.name
--      FROM reviews r
--      JOIN products p ON p.id = r.product_id
--      ORDER BY r.created_at;
--
-- d) Check if temp files were created by looking at the
--    EXPLAIN (ANALYZE, BUFFERS) output for "Sort Method:
--    external merge  Disk: ...".
--
-- e) Reset:
--      RESET work_mem;
--      RESET log_temp_files;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: pg_stat_statements -- top queries
-- -------------------------------------------------------------
-- a) Make sure the extension is loaded:
--      SELECT * FROM pg_available_extensions
--      WHERE name = 'pg_stat_statements';
--
-- b) Reset counters to start fresh:
--      SELECT pg_stat_statements_reset();
--
-- c) Run several different queries:
--      SELECT count(*) FROM orders;
--      SELECT avg(total) FROM orders WHERE status = 'delivered';
--      SELECT * FROM products WHERE price > 100 ORDER BY price;
--      SELECT c.first_name, count(o.id)
--      FROM customers c JOIN orders o ON o.customer_id = c.id
--      GROUP BY c.first_name;
--
-- d) Query pg_stat_statements for the top 5 queries by
--    total_exec_time:
--      SELECT
--        substr(query, 1, 60) AS query,
--        calls,
--        round(total_exec_time::numeric, 2) AS total_ms,
--        round(mean_exec_time::numeric, 2)  AS avg_ms,
--        rows
--      FROM pg_stat_statements
--      WHERE dbid = (SELECT oid FROM pg_database WHERE datname = current_database())
--      ORDER BY total_exec_time DESC
--      LIMIT 5;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: Autovacuum settings inspection
-- -------------------------------------------------------------
-- a) Show the current autovacuum settings:
--      SELECT name, setting, unit
--      FROM pg_settings
--      WHERE name LIKE 'autovacuum%'
--      ORDER BY name;
--
-- b) Calculate the VACUUM trigger threshold for the orders
--    table (30 rows in our sample):
--      threshold + scale_factor × reltuples
--    Use the defaults: threshold=50, scale_factor=0.2
--    So: 50 + 0.2 × 30 = 56 dead tuples needed.
--
-- c) For a hypothetical 10M-row table, how many dead tuples
--    would trigger VACUUM with default settings?
--    50 + 0.2 × 10,000,000 = 2,000,050
--    That's a lot! How would you override this per-table?
--    Write the ALTER TABLE command (don't execute it).
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 7: ALTER SYSTEM and reload
-- -------------------------------------------------------------
-- a) Change log_min_duration_statement to 500ms:
--      ALTER SYSTEM SET log_min_duration_statement = 500;
--
-- b) Reload the configuration:
--      SELECT pg_reload_conf();
--
-- c) Verify:
--      SHOW log_min_duration_statement;
--      SELECT name, setting, source
--      FROM pg_settings
--      WHERE name = 'log_min_duration_statement';
--    The source should say 'configuration file'.
--
-- d) Reset it back:
--      ALTER SYSTEM RESET log_min_duration_statement;
--      SELECT pg_reload_conf();
--      SHOW log_min_duration_statement;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 8: Configuration audit
-- -------------------------------------------------------------
-- Write a query that returns all non-default settings with
-- their context, source, and whether a restart is pending:
--
--   SELECT
--     name,
--     setting,
--     unit,
--     context,
--     source,
--     pending_restart
--   FROM pg_settings
--   WHERE source <> 'default'
--   ORDER BY context, name;
--
-- Identify any parameters where pending_restart = true.
-- Those require a server restart to take effect.
-- -------------------------------------------------------------


-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1:
-- a)
SELECT name, setting, unit
FROM pg_settings
WHERE name IN (
    'shared_buffers',
    'work_mem',
    'maintenance_work_mem',
    'effective_cache_size',
    'max_connections'
)
ORDER BY name;

-- b)
SELECT name, setting, unit, context, source
FROM pg_settings
WHERE source <> 'default'
ORDER BY name;


-- Exercise 2:
-- a)
SELECT name, setting, unit, context
FROM pg_settings
WHERE context = 'postmaster'
ORDER BY name;
-- Count them:
SELECT count(*)
FROM pg_settings
WHERE context = 'postmaster';

-- b)
SELECT name, setting, unit
FROM pg_settings
WHERE name IN ('shared_buffers', 'max_connections', 'wal_level');

-- c)
SET max_connections = 200;
-- ERROR:  parameter "max_connections" cannot be changed without restarting the server


-- Exercise 3:
-- a)
SHOW work_mem;

-- b)
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders ORDER BY total DESC;

-- c)
SET work_mem = '64MB';

-- d)
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM orders ORDER BY total DESC;
-- With low work_mem you may see "Sort Method: external merge  Disk: ..."
-- With 64MB you should see "Sort Method: quicksort  Memory: ..."
-- Execution time should be lower with in-memory sort.

-- e)
RESET work_mem;


-- Exercise 4:
-- a)
SET log_temp_files = 0;

-- b)
SET work_mem = '64kB';

-- c)
SELECT r.*, p.name
FROM reviews r
JOIN products p ON p.id = r.product_id
ORDER BY r.created_at;

-- d)
EXPLAIN (ANALYZE, BUFFERS)
SELECT r.*, p.name
FROM reviews r
JOIN products p ON p.id = r.product_id
ORDER BY r.created_at;
-- Look for "Sort Method: external merge  Disk: ..." in the output.

-- e)
RESET work_mem;
RESET log_temp_files;


-- Exercise 5:
-- a)
SELECT * FROM pg_available_extensions
WHERE name = 'pg_stat_statements';

-- b)
SELECT pg_stat_statements_reset();

-- c)
SELECT count(*) FROM orders;
SELECT avg(total) FROM orders WHERE status = 'delivered';
SELECT * FROM products WHERE price > 100 ORDER BY price;
SELECT c.first_name, count(o.id)
FROM customers c JOIN orders o ON o.customer_id = c.id
GROUP BY c.first_name;

-- d)
SELECT
    substr(query, 1, 60) AS query,
    calls,
    round(total_exec_time::numeric, 2) AS total_ms,
    round(mean_exec_time::numeric, 2)  AS avg_ms,
    rows
FROM pg_stat_statements
WHERE dbid = (SELECT oid FROM pg_database WHERE datname = current_database())
ORDER BY total_exec_time DESC
LIMIT 5;


-- Exercise 6:
-- a)
SELECT name, setting, unit
FROM pg_settings
WHERE name LIKE 'autovacuum%'
ORDER BY name;

-- b)
-- threshold + scale_factor * reltuples = 50 + 0.2 * 30 = 56
-- So 56 dead tuples are needed to trigger autovacuum on orders.
SELECT
    50 + 0.2 * reltuples AS vacuum_trigger_threshold
FROM pg_class
WHERE relname = 'orders';

-- c)
-- For a 10M-row table: 50 + 0.2 * 10,000,000 = 2,000,050
-- To lower the threshold per-table:
ALTER TABLE orders SET (
    autovacuum_vacuum_scale_factor = 0.01,
    autovacuum_vacuum_threshold = 1000
);
-- With these settings: 1000 + 0.01 * 10,000,000 = 101,000 dead tuples trigger VACUUM.


-- Exercise 7:
-- a)
ALTER SYSTEM SET log_min_duration_statement = 500;

-- b)
SELECT pg_reload_conf();

-- c)
SHOW log_min_duration_statement;
SELECT name, setting, source
FROM pg_settings
WHERE name = 'log_min_duration_statement';
-- source should be 'configuration file'

-- d)
ALTER SYSTEM RESET log_min_duration_statement;
SELECT pg_reload_conf();
SHOW log_min_duration_statement;


-- Exercise 8:
SELECT
    name,
    setting,
    unit,
    context,
    source,
    pending_restart
FROM pg_settings
WHERE source <> 'default'
ORDER BY context, name;
-- Any rows with pending_restart = true require a server restart
-- to apply the new value.

*/
