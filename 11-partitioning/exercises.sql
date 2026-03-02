-- =============================================================
-- Module 11 -- Table Partitioning: Exercises
-- =============================================================
-- These exercises use standalone partitioned tables (not the
-- existing e-commerce tables) so you can experiment freely.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Range partitioning by date
-- -------------------------------------------------------------
-- Create a partitioned table `access_logs` with columns:
--   id          BIGSERIAL
--   user_id     INT NOT NULL
--   path        TEXT NOT NULL
--   status_code INT NOT NULL
--   created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
-- Partition by RANGE on created_at.
-- Create four quarterly partitions for 2024 (Q1-Q4).
-- Add a DEFAULT partition for anything outside 2024.
-- Insert a few test rows in different quarters and verify
-- which partition they land in using:
--   SELECT tableoid::regclass, * FROM access_logs;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: List partitioning
-- -------------------------------------------------------------
-- Create a partitioned table `tickets` with columns:
--   id          SERIAL
--   title       TEXT NOT NULL
--   priority    TEXT NOT NULL CHECK (priority IN ('low','medium','high','critical'))
--   created_at  TIMESTAMPTZ DEFAULT now()
-- Partition by LIST on priority.
-- Create partitions:
--   tickets_low      -> 'low'
--   tickets_medium   -> 'medium'
--   tickets_urgent   -> 'high', 'critical'
-- Insert one ticket per priority level.
-- Query: SELECT tableoid::regclass, * FROM tickets;
-- Confirm that 'high' and 'critical' share tickets_urgent.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: Hash partitioning
-- -------------------------------------------------------------
-- Create a partitioned table `sessions` with columns:
--   id          BIGSERIAL
--   user_id     INT NOT NULL
--   token       TEXT NOT NULL
--   created_at  TIMESTAMPTZ DEFAULT now()
-- Partition by HASH on user_id with MODULUS 4 (4 partitions).
-- Insert 20 rows with user_id from 1 to 20.
-- Count rows per partition:
--   SELECT tableoid::regclass AS partition, count(*)
--   FROM sessions GROUP BY 1 ORDER BY 1;
-- Observe that the distribution is roughly even.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 4: Partition pruning with EXPLAIN
-- -------------------------------------------------------------
-- Using the access_logs table from Exercise 1:
-- a) Run EXPLAIN on a query filtering Q3 only:
--      EXPLAIN SELECT * FROM access_logs
--      WHERE created_at >= '2024-07-01'
--        AND created_at <  '2024-10-01';
--    Confirm only the Q3 partition appears in the plan.
--
-- b) Disable pruning and re-run:
--      SET enable_partition_pruning = off;
--      EXPLAIN SELECT * FROM access_logs
--      WHERE created_at >= '2024-07-01'
--        AND created_at <  '2024-10-01';
--    Observe all partitions in the plan.
--
-- c) Re-enable pruning:
--      SET enable_partition_pruning = on;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: Unique constraint with partition key
-- -------------------------------------------------------------
-- Using the access_logs table:
-- a) Try adding a PRIMARY KEY on (id) alone:
--      ALTER TABLE access_logs ADD PRIMARY KEY (id);
--    Observe the error.
--
-- b) Add a PRIMARY KEY that includes the partition key:
--      ALTER TABLE access_logs ADD PRIMARY KEY (id, created_at);
--    This should succeed.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: Attach and detach partitions
-- -------------------------------------------------------------
-- a) Create a standalone table for 2025 Q1 data:
--      CREATE TABLE access_logs_2025q1
--        (LIKE access_logs INCLUDING DEFAULTS INCLUDING CONSTRAINTS);
--
-- b) Add a CHECK constraint matching the intended bounds:
--      ALTER TABLE access_logs_2025q1 ADD CONSTRAINT chk_2025q1
--        CHECK (created_at >= '2025-01-01' AND created_at < '2025-04-01');
--
-- c) Insert a test row into the standalone table:
--      INSERT INTO access_logs_2025q1 (user_id, path, status_code, created_at)
--      VALUES (1, '/test', 200, '2025-02-15');
--
-- d) Attach it to access_logs:
--      ALTER TABLE access_logs ATTACH PARTITION access_logs_2025q1
--        FOR VALUES FROM ('2025-01-01') TO ('2025-04-01');
--
-- e) Verify the row is visible through the parent:
--      SELECT tableoid::regclass, * FROM access_logs
--      WHERE created_at >= '2025-01-01';
--
-- f) Detach it:
--      ALTER TABLE access_logs DETACH PARTITION access_logs_2025q1;
--
-- g) Confirm the table still exists but is no longer a partition:
--      SELECT * FROM access_logs_2025q1;
--      \d+ access_logs
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 7: Sub-partitioning
-- -------------------------------------------------------------
-- Create a partitioned table `metrics` with columns:
--   id         BIGSERIAL
--   region     TEXT NOT NULL
--   value      NUMERIC(12,2) NOT NULL
--   recorded_at TIMESTAMPTZ NOT NULL
-- Partition by RANGE on recorded_at.
-- Create a partition for 2024 H1 (Jan-Jun) and make it
-- sub-partitioned by LIST on region:
--   metrics_2024h1_us  -> 'US'
--   metrics_2024h1_eu  -> 'EU'
--   metrics_2024h1_other -> DEFAULT
-- Create a simple (non-sub-partitioned) partition for 2024 H2.
-- Insert rows and verify routing:
--   INSERT INTO metrics (region, value, recorded_at) VALUES
--     ('US', 100, '2024-03-15'),
--     ('EU', 200, '2024-02-10'),
--     ('JP', 300, '2024-05-20'),
--     ('US', 400, '2024-09-01');
--   SELECT tableoid::regclass, * FROM metrics;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 8: Inspect partition layout
-- -------------------------------------------------------------
-- Write a query against pg_inherits, pg_class, and
-- pg_get_expr() that lists every partition of access_logs
-- with its bounds.  Expected columns:
--   parent_table | partition_name | partition_bounds
-- Sort by partition_name.
--
-- Hint:
--   SELECT
--     parent.relname,
--     child.relname,
--     pg_get_expr(child.relpartbound, child.oid)
--   FROM pg_inherits
--   JOIN pg_class parent ON pg_inherits.inhparent = parent.oid
--   JOIN pg_class child  ON pg_inherits.inhrelid  = child.oid
--   WHERE parent.relname = 'access_logs'
--   ORDER BY child.relname;
-- -------------------------------------------------------------




-- =============================================================
-- CLEANUP (run when you're done experimenting)
-- =============================================================
-- DROP TABLE IF EXISTS access_logs CASCADE;
-- DROP TABLE IF EXISTS tickets CASCADE;
-- DROP TABLE IF EXISTS sessions CASCADE;
-- DROP TABLE IF EXISTS metrics CASCADE;
-- DROP TABLE IF EXISTS access_logs_2025q1 CASCADE;


-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1:
CREATE TABLE access_logs (
    id          BIGSERIAL,
    user_id     INT NOT NULL,
    path        TEXT NOT NULL,
    status_code INT NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
) PARTITION BY RANGE (created_at);

CREATE TABLE access_logs_2024q1 PARTITION OF access_logs
    FOR VALUES FROM ('2024-01-01') TO ('2024-04-01');
CREATE TABLE access_logs_2024q2 PARTITION OF access_logs
    FOR VALUES FROM ('2024-04-01') TO ('2024-07-01');
CREATE TABLE access_logs_2024q3 PARTITION OF access_logs
    FOR VALUES FROM ('2024-07-01') TO ('2024-10-01');
CREATE TABLE access_logs_2024q4 PARTITION OF access_logs
    FOR VALUES FROM ('2024-10-01') TO ('2025-01-01');

CREATE TABLE access_logs_default PARTITION OF access_logs DEFAULT;

INSERT INTO access_logs (user_id, path, status_code, created_at) VALUES
    (1, '/home',    200, '2024-02-15 10:00:00+00'),
    (2, '/api/data',200, '2024-05-20 14:30:00+00'),
    (3, '/login',   302, '2024-08-10 09:00:00+00'),
    (4, '/profile', 200, '2024-11-25 16:00:00+00'),
    (5, '/old',     404, '2023-06-01 12:00:00+00');

SELECT tableoid::regclass, * FROM access_logs;


-- Exercise 2:
CREATE TABLE tickets (
    id          SERIAL,
    title       TEXT NOT NULL,
    priority    TEXT NOT NULL CHECK (priority IN ('low','medium','high','critical')),
    created_at  TIMESTAMPTZ DEFAULT now()
) PARTITION BY LIST (priority);

CREATE TABLE tickets_low PARTITION OF tickets
    FOR VALUES IN ('low');
CREATE TABLE tickets_medium PARTITION OF tickets
    FOR VALUES IN ('medium');
CREATE TABLE tickets_urgent PARTITION OF tickets
    FOR VALUES IN ('high', 'critical');

INSERT INTO tickets (title, priority) VALUES
    ('Minor UI glitch',       'low'),
    ('Slow report page',      'medium'),
    ('Payment failure',       'high'),
    ('System outage',         'critical');

SELECT tableoid::regclass, * FROM tickets;


-- Exercise 3:
CREATE TABLE sessions (
    id          BIGSERIAL,
    user_id     INT NOT NULL,
    token       TEXT NOT NULL,
    created_at  TIMESTAMPTZ DEFAULT now()
) PARTITION BY HASH (user_id);

CREATE TABLE sessions_p0 PARTITION OF sessions
    FOR VALUES WITH (MODULUS 4, REMAINDER 0);
CREATE TABLE sessions_p1 PARTITION OF sessions
    FOR VALUES WITH (MODULUS 4, REMAINDER 1);
CREATE TABLE sessions_p2 PARTITION OF sessions
    FOR VALUES WITH (MODULUS 4, REMAINDER 2);
CREATE TABLE sessions_p3 PARTITION OF sessions
    FOR VALUES WITH (MODULUS 4, REMAINDER 3);

INSERT INTO sessions (user_id, token)
SELECT g, md5(g::text)
FROM generate_series(1, 20) AS g;

SELECT tableoid::regclass AS partition, count(*)
FROM sessions
GROUP BY 1
ORDER BY 1;


-- Exercise 4:
-- a) Partition pruning enabled (default):
EXPLAIN SELECT * FROM access_logs
WHERE created_at >= '2024-07-01'
  AND created_at <  '2024-10-01';
-- The plan should only scan access_logs_2024q3.

-- b) Disable pruning:
SET enable_partition_pruning = off;
EXPLAIN SELECT * FROM access_logs
WHERE created_at >= '2024-07-01'
  AND created_at <  '2024-10-01';
-- The plan now scans ALL partitions (q1, q2, q3, q4, default).

-- c) Re-enable:
SET enable_partition_pruning = on;


-- Exercise 5:
-- a) This fails:
ALTER TABLE access_logs ADD PRIMARY KEY (id);
-- ERROR: unique constraint on partitioned table must include
--        all partition key columns

-- b) This succeeds (includes partition key):
ALTER TABLE access_logs ADD PRIMARY KEY (id, created_at);


-- Exercise 6:
-- a) Create standalone table:
CREATE TABLE access_logs_2025q1
    (LIKE access_logs INCLUDING DEFAULTS INCLUDING CONSTRAINTS);

-- b) Add CHECK constraint:
ALTER TABLE access_logs_2025q1 ADD CONSTRAINT chk_2025q1
    CHECK (created_at >= '2025-01-01' AND created_at < '2025-04-01');

-- c) Insert test row:
INSERT INTO access_logs_2025q1 (user_id, path, status_code, created_at)
VALUES (1, '/test', 200, '2025-02-15');

-- d) Attach to parent:
ALTER TABLE access_logs ATTACH PARTITION access_logs_2025q1
    FOR VALUES FROM ('2025-01-01') TO ('2025-04-01');

-- e) Verify through parent:
SELECT tableoid::regclass, * FROM access_logs
WHERE created_at >= '2025-01-01';

-- f) Detach:
ALTER TABLE access_logs DETACH PARTITION access_logs_2025q1;

-- g) Confirm standalone table still exists:
SELECT * FROM access_logs_2025q1;
-- \d+ access_logs   -- shows partition list without 2025q1


-- Exercise 7:
CREATE TABLE metrics (
    id          BIGSERIAL,
    region      TEXT NOT NULL,
    value       NUMERIC(12,2) NOT NULL,
    recorded_at TIMESTAMPTZ NOT NULL
) PARTITION BY RANGE (recorded_at);

-- 2024 H1: sub-partitioned by LIST on region
CREATE TABLE metrics_2024h1 PARTITION OF metrics
    FOR VALUES FROM ('2024-01-01') TO ('2024-07-01')
    PARTITION BY LIST (region);

CREATE TABLE metrics_2024h1_us PARTITION OF metrics_2024h1
    FOR VALUES IN ('US');
CREATE TABLE metrics_2024h1_eu PARTITION OF metrics_2024h1
    FOR VALUES IN ('EU');
CREATE TABLE metrics_2024h1_other PARTITION OF metrics_2024h1
    DEFAULT;

-- 2024 H2: simple partition (no sub-partitioning)
CREATE TABLE metrics_2024h2 PARTITION OF metrics
    FOR VALUES FROM ('2024-07-01') TO ('2025-01-01');

INSERT INTO metrics (region, value, recorded_at) VALUES
    ('US', 100, '2024-03-15'),
    ('EU', 200, '2024-02-10'),
    ('JP', 300, '2024-05-20'),
    ('US', 400, '2024-09-01');

SELECT tableoid::regclass, * FROM metrics;
-- Expected routing:
--   US/2024-03 -> metrics_2024h1_us
--   EU/2024-02 -> metrics_2024h1_eu
--   JP/2024-05 -> metrics_2024h1_other (DEFAULT sub-partition)
--   US/2024-09 -> metrics_2024h2 (no sub-partitioning)


-- Exercise 8:
SELECT
    parent.relname  AS parent_table,
    child.relname   AS partition_name,
    pg_get_expr(child.relpartbound, child.oid) AS partition_bounds
FROM pg_inherits
JOIN pg_class parent ON pg_inherits.inhparent = parent.oid
JOIN pg_class child  ON pg_inherits.inhrelid  = child.oid
WHERE parent.relname = 'access_logs'
ORDER BY child.relname;

*/
