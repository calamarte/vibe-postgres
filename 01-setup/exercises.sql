-- =============================================================
-- Module 01 -- Environment Setup and psql Essentials
-- Exercises
-- =============================================================
--
-- Instructions:
--   1. Connect to the course database:
--      docker exec -it pg-course psql -U student -d course
--   2. Enable timing so you see how long each query takes:
--      \timing
--   3. Work through each exercise below, writing your SQL in the
--      blank space provided.
--   4. Solutions are at the bottom of this file in a comment block.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Explore the schema with psql meta-commands
-- -------------------------------------------------------------
-- a) List all user tables in the public schema.
-- b) Describe the 'orders' table to see its columns, types,
--    indexes, and constraints.
-- c) List all indexes in the database.
--
-- (These are psql meta-commands, not SQL. Type them at the
--  psql prompt directly.)




-- -------------------------------------------------------------
-- Exercise 2: List all tables with their estimated row counts
-- -------------------------------------------------------------
-- Write a query against pg_stat_user_tables that returns:
--   - table name
--   - estimated number of live rows
-- Order by row count descending.




-- -------------------------------------------------------------
-- Exercise 3: Table and index sizes
-- -------------------------------------------------------------
-- Write a query that returns for every user table:
--   - schema name
--   - table name
--   - total size (table + indexes), human-readable
--   - table-only size, human-readable
--   - indexes-only size, human-readable
-- Order by total size descending.
-- Hint: pg_total_relation_size, pg_relation_size, pg_indexes_size,
--       pg_size_pretty.




-- -------------------------------------------------------------
-- Exercise 4: Find all foreign keys in the public schema
-- -------------------------------------------------------------
-- Using information_schema, write a query that shows:
--   - source table
--   - source column
--   - referenced (foreign) table
--   - referenced column
-- Order alphabetically by source table, then source column.




-- -------------------------------------------------------------
-- Exercise 5: Columns of the 'products' table
-- -------------------------------------------------------------
-- Using information_schema.columns, retrieve:
--   - column name
--   - data type
--   - is_nullable
--   - column_default
-- for the 'products' table, in ordinal (definition) order.




-- -------------------------------------------------------------
-- Exercise 6: Index details from pg_catalog
-- -------------------------------------------------------------
-- Write a query that shows for each index on the 'products' table:
--   - index name
--   - whether it is unique
--   - the index access method (btree, gin, gist, etc.)
--   - the index size, human-readable
-- Hint: join pg_index, pg_class (for both index and table),
--       and pg_am.




-- -------------------------------------------------------------
-- Exercise 7: Check installed extensions
-- -------------------------------------------------------------
-- Write a query that lists all installed extensions with their
-- names and versions, ordered by name.
-- Which extensions does this course database have pre-installed?




-- -------------------------------------------------------------
-- Exercise 8: Total database size
-- -------------------------------------------------------------
-- Write a single query that returns the total size of the
-- current database in a human-readable format.




-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1 (psql meta-commands, not SQL):
-- a)
\dt
-- b)
\d orders
-- c)
\di


-- Exercise 2:
SELECT
    relname    AS table_name,
    n_live_tup AS estimated_rows
FROM pg_stat_user_tables
ORDER BY n_live_tup DESC;


-- Exercise 3:
SELECT
    schemaname,
    relname                                           AS table_name,
    pg_size_pretty(pg_total_relation_size(relid))     AS total_size,
    pg_size_pretty(pg_relation_size(relid))           AS table_size,
    pg_size_pretty(pg_indexes_size(relid))            AS indexes_size
FROM pg_stat_user_tables
ORDER BY pg_total_relation_size(relid) DESC;


-- Exercise 4:
SELECT
    tc.table_name   AS source_table,
    kcu.column_name AS source_column,
    ccu.table_name  AS foreign_table,
    ccu.column_name AS foreign_column
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
    ON tc.constraint_name = kcu.constraint_name
   AND tc.table_schema    = kcu.table_schema
JOIN information_schema.constraint_column_usage ccu
    ON tc.constraint_name = ccu.constraint_name
   AND tc.table_schema    = ccu.table_schema
WHERE tc.constraint_type = 'FOREIGN KEY'
  AND tc.table_schema    = 'public'
ORDER BY tc.table_name, kcu.column_name;


-- Exercise 5:
SELECT
    column_name,
    data_type,
    is_nullable,
    column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name   = 'products'
ORDER BY ordinal_position;


-- Exercise 6:
SELECT
    idx_cls.relname                                AS index_name,
    ix.indisunique                                 AS is_unique,
    am.amname                                      AS access_method,
    pg_size_pretty(pg_relation_size(idx_cls.oid))  AS index_size
FROM pg_index ix
JOIN pg_class tbl_cls ON tbl_cls.oid = ix.indrelid
JOIN pg_class idx_cls ON idx_cls.oid = ix.indexrelid
JOIN pg_am am         ON am.oid      = idx_cls.relam
WHERE tbl_cls.relname = 'products'
ORDER BY idx_cls.relname;


-- Exercise 7:
SELECT extname, extversion
FROM pg_extension
ORDER BY extname;
-- Expected: pg_stat_statements, pg_trgm, pgcrypto, plpgsql


-- Exercise 8:
SELECT pg_size_pretty(pg_database_size(current_database())) AS db_size;

*/
