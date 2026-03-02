-- =============================================================
-- Module 14 -- Replication: Exercises
-- =============================================================
-- Replication requires multiple PostgreSQL instances.
-- Some exercises are conceptual (write the config/SQL but don't
-- run them), others use views that work on a single node.
--
-- Exercises marked [CONCEPTUAL] should be written but not
-- executed -- they describe multi-server setups.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Check replication readiness
-- -------------------------------------------------------------
-- a) Verify the current wal_level:
--      SHOW wal_level;
--    It should be 'replica' (our docker-compose default).
--
-- b) Check max_wal_senders and max_replication_slots:
--      SHOW max_wal_senders;
--      SHOW max_replication_slots;
--
-- c) What is the current WAL position?
--      SELECT pg_current_wal_lsn();
--
-- d) How much WAL has been written since server start?
--      SELECT pg_wal_lsn_diff(
--               pg_current_wal_lsn(),
--               '0/0'
--             ) / 1024 / 1024 AS total_wal_mb;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: Replication roles and slots
-- -------------------------------------------------------------
-- a) Create a replication role:
--      CREATE ROLE replicator LOGIN REPLICATION PASSWORD 'rep123';
--
-- b) Create a physical replication slot:
--      SELECT pg_create_physical_replication_slot('standby1_slot');
--
-- c) List all replication slots:
--      SELECT slot_name, slot_type, active
--      FROM pg_replication_slots;
--
-- d) Drop the slot (since we don't have a real standby):
--      SELECT pg_drop_replication_slot('standby1_slot');
--
-- e) Clean up: DROP ROLE replicator;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: [CONCEPTUAL] Streaming replication setup
-- -------------------------------------------------------------
-- Write (but don't execute) the complete configuration for a
-- two-node streaming replication cluster:
--
-- Primary (192.168.1.10):
--   - postgresql.conf settings for replication
--   - pg_hba.conf entry for the standby
--   - Create replication slot
--
-- Standby (192.168.1.20):
--   - pg_basebackup command to bootstrap
--   - postgresql.conf settings (primary_conninfo, etc.)
--
-- Write your answers as SQL comments below:
-- -------------------------------------------------------------

-- PRIMARY postgresql.conf:
-- wal_level = replica
-- max_wal_senders = 5
-- max_replication_slots = 5
-- wal_keep_size = 1GB
-- listen_addresses = '*'

-- PRIMARY pg_hba.conf:
-- host  replication  replicator  192.168.1.20/32  scram-sha-256

-- PRIMARY SQL:
-- CREATE ROLE replicator LOGIN REPLICATION PASSWORD 'strongpw';
-- SELECT pg_create_physical_replication_slot('standby_slot');

-- STANDBY bootstrap:
-- pg_basebackup -h 192.168.1.10 -U replicator -D /data -Fp -Xs -R

-- STANDBY postgresql.conf:
-- primary_conninfo = 'host=192.168.1.10 port=5432 user=replicator password=strongpw application_name=standby1'
-- primary_slot_name = 'standby_slot'
-- hot_standby = on


-- -------------------------------------------------------------
-- Exercise 4: Monitoring views (single node)
-- -------------------------------------------------------------
-- Even on a single node, you can inspect the monitoring views.
--
-- a) Check pg_stat_replication (will be empty with no standbys):
--      SELECT * FROM pg_stat_replication;
--
-- b) Check pg_stat_wal_receiver (empty on a primary):
--      SELECT * FROM pg_stat_wal_receiver;
--
-- c) Query pg_stat_wal for WAL activity:
--      SELECT * FROM pg_stat_wal;
--
-- d) How would you calculate replication lag in bytes if you
--    had a standby? Write the query:
--      SELECT
--        client_addr,
--        application_name,
--        pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn) AS lag_bytes,
--        pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn) / 1024 AS lag_kb
--      FROM pg_stat_replication;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: Logical replication -- publications
-- -------------------------------------------------------------
-- a) Verify wal_level supports logical replication:
--      SHOW wal_level;
--    If it says 'replica', we'd need to change it to 'logical'
--    and restart. For this exercise, just note what's needed.
--
-- b) Write the commands to create publications (don't execute
--    if wal_level is not 'logical'):
--
--    -- Publish only the products table
--    -- CREATE PUBLICATION pub_products FOR TABLE products;
--
--    -- Publish all tables in public schema
--    -- CREATE PUBLICATION pub_all_public FOR TABLES IN SCHEMA public;
--
--    -- Publish only INSERTs on the audit_log table
--    -- CREATE PUBLICATION pub_audit FOR TABLE audit_log
--    --   WITH (publish = 'insert');
--
-- c) How would you check replica identity for a table?
--      SELECT relname, relreplident
--      FROM pg_class
--      WHERE relname IN ('orders', 'products', 'audit_log');
--    'd' = default (primary key), 'f' = full, 'n' = nothing
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: [CONCEPTUAL] Logical replication setup
-- -------------------------------------------------------------
-- Design a logical replication setup where:
-- - Publisher: our course database (products + orders tables)
-- - Subscriber: an analytics database that receives a copy
--
-- Write the commands for both sides:
-- -------------------------------------------------------------

-- PUBLISHER (course database):
-- ALTER SYSTEM SET wal_level = 'logical';
-- -- restart required
--
-- CREATE PUBLICATION analytics_pub FOR TABLE products, orders;

-- SUBSCRIBER (analytics database):
-- -- First, create the tables with the same schema
-- -- (logical replication does NOT replicate DDL)
--
-- CREATE SUBSCRIPTION analytics_sub
--   CONNECTION 'host=publisher_host port=5432 dbname=course user=replicator password=pw'
--   PUBLICATION analytics_pub;


-- -------------------------------------------------------------
-- Exercise 7: Replication-related system functions
-- -------------------------------------------------------------
-- a) Get the current WAL LSN (Log Sequence Number):
--      SELECT pg_current_wal_lsn();
--
-- b) Get the current WAL insert LSN:
--      SELECT pg_current_wal_insert_lsn();
--
-- c) Calculate the difference between two LSNs in bytes:
--      SELECT pg_wal_lsn_diff(
--        pg_current_wal_lsn(),
--        '0/1000000'
--      );
--
-- d) Identify WAL file for a given LSN:
--      SELECT pg_walfile_name(pg_current_wal_lsn());
--
-- e) Switch to a new WAL file (force a segment boundary):
--      SELECT pg_switch_wal();
--      SELECT pg_current_wal_lsn();  -- notice it jumped
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 8: [CONCEPTUAL] Failover checklist
-- -------------------------------------------------------------
-- Write the step-by-step failover procedure as comments.
-- Assume:
--   Primary: 192.168.1.10 (failed)
--   Standby: 192.168.1.20 (to be promoted)
--   Application connection string points to 192.168.1.10
-- -------------------------------------------------------------

-- Step 1: Verify primary is truly down
--   pg_isready -h 192.168.1.10

-- Step 2: Promote standby
--   On standby: SELECT pg_promote();
--   Or: pg_ctl promote -D /data

-- Step 3: Verify standby is now primary
--   On 192.168.1.20: SELECT pg_is_in_recovery();
--   Should return 'false' (no longer in recovery = is primary)

-- Step 4: Update application connection strings
--   Point app to 192.168.1.20

-- Step 5: (Later) Rebuild old primary as standby
--   pg_basebackup -h 192.168.1.20 -U replicator -D /data -Fp -Xs -R
--   Start old primary as new standby


-- =============================================================
-- CLEANUP
-- =============================================================
-- DROP ROLE IF EXISTS replicator;


-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1:
-- a)
SHOW wal_level;
-- Should return 'replica'

-- b)
SHOW max_wal_senders;
SHOW max_replication_slots;

-- c)
SELECT pg_current_wal_lsn();

-- d)
SELECT pg_wal_lsn_diff(
           pg_current_wal_lsn(),
           '0/0'
       ) / 1024 / 1024 AS total_wal_mb;


-- Exercise 2:
-- a)
CREATE ROLE replicator LOGIN REPLICATION PASSWORD 'rep123';

-- b)
SELECT pg_create_physical_replication_slot('standby1_slot');

-- c)
SELECT slot_name, slot_type, active
FROM pg_replication_slots;

-- d)
SELECT pg_drop_replication_slot('standby1_slot');

-- e)
DROP ROLE replicator;


-- Exercise 3: [CONCEPTUAL]
-- PRIMARY postgresql.conf:
--   wal_level = replica
--   max_wal_senders = 5
--   max_replication_slots = 5
--   wal_keep_size = 1GB
--   listen_addresses = '*'

-- PRIMARY pg_hba.conf:
--   host  replication  replicator  192.168.1.20/32  scram-sha-256

-- PRIMARY SQL:
CREATE ROLE replicator LOGIN REPLICATION PASSWORD 'strongpw';
SELECT pg_create_physical_replication_slot('standby_slot');

-- STANDBY bootstrap (shell):
--   pg_basebackup -h 192.168.1.10 -U replicator -D /data -Fp -Xs -R

-- STANDBY postgresql.conf:
--   primary_conninfo = 'host=192.168.1.10 port=5432 user=replicator password=strongpw application_name=standby1'
--   primary_slot_name = 'standby_slot'
--   hot_standby = on


-- Exercise 4:
-- a)
SELECT * FROM pg_stat_replication;
-- Empty on a single node with no standbys.

-- b)
SELECT * FROM pg_stat_wal_receiver;
-- Empty on a primary (only populated on standbys).

-- c)
SELECT * FROM pg_stat_wal;

-- d) Replication lag query (returns results only when standbys exist):
SELECT
    client_addr,
    application_name,
    pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn) AS lag_bytes,
    pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn) / 1024 AS lag_kb
FROM pg_stat_replication;


-- Exercise 5:
-- a)
SHOW wal_level;
-- If 'replica', change to 'logical' for logical replication:
-- ALTER SYSTEM SET wal_level = 'logical';
-- Then restart the server.

-- b)
-- Publish only the products table:
CREATE PUBLICATION pub_products FOR TABLE products;

-- Publish all tables in public schema:
CREATE PUBLICATION pub_all_public FOR TABLES IN SCHEMA public;

-- Publish only INSERTs on the audit_log table:
CREATE PUBLICATION pub_audit FOR TABLE audit_log
  WITH (publish = 'insert');

-- c)
SELECT relname, relreplident
FROM pg_class
WHERE relname IN ('orders', 'products', 'audit_log');
-- 'd' = default (uses primary key)
-- 'f' = full (entire row)
-- 'n' = nothing (no replica identity)


-- Exercise 6: [CONCEPTUAL]
-- PUBLISHER (course database):
ALTER SYSTEM SET wal_level = 'logical';
-- Restart required after this change.

CREATE PUBLICATION analytics_pub FOR TABLE products, orders;

-- SUBSCRIBER (analytics database):
-- First, create matching table schemas (logical replication does NOT replicate DDL).
-- Then create the subscription:
CREATE SUBSCRIPTION analytics_sub
  CONNECTION 'host=publisher_host port=5432 dbname=course user=replicator password=pw'
  PUBLICATION analytics_pub;


-- Exercise 7:
-- a)
SELECT pg_current_wal_lsn();

-- b)
SELECT pg_current_wal_insert_lsn();

-- c)
SELECT pg_wal_lsn_diff(
    pg_current_wal_lsn(),
    '0/1000000'
);

-- d)
SELECT pg_walfile_name(pg_current_wal_lsn());

-- e)
SELECT pg_switch_wal();
SELECT pg_current_wal_lsn();
-- The LSN should jump to a new WAL segment boundary.


-- Exercise 8: [CONCEPTUAL] Failover checklist
-- Step 1: Verify primary is truly down
--   pg_isready -h 192.168.1.10
--   If no response, primary is down.

-- Step 2: Promote standby to primary
--   On standby (192.168.1.20):
SELECT pg_promote();
--   Or via shell: pg_ctl promote -D /data

-- Step 3: Verify standby is now primary
SELECT pg_is_in_recovery();
--   Should return false (no longer in recovery = is now primary).

-- Step 4: Update application connection strings
--   Change app config to point to 192.168.1.20 instead of 192.168.1.10.

-- Step 5: (Later) Rebuild old primary as new standby
--   pg_basebackup -h 192.168.1.20 -U replicator -D /data -Fp -Xs -R
--   Start the old primary, which now runs as a standby of the new primary.

-- Cleanup:
DROP ROLE IF EXISTS replicator;

*/
