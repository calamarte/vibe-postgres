-- =============================================================
-- Module 12 -- Roles and Security: Exercises
-- =============================================================
-- These exercises create and manipulate roles and policies.
-- Run them as the `student` superuser (the default docker user).
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Create roles with different attributes
-- -------------------------------------------------------------
-- a) Create a login role `shop_reader` with password 'read123'
--    and NOINHERIT.
-- b) Create a login role `shop_writer` with password 'write123'.
-- c) Create a group role `shop_staff` (no login).
-- d) Add shop_reader and shop_writer to shop_staff.
-- e) List roles with \du and confirm attributes.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: Grant table privileges
-- -------------------------------------------------------------
-- a) Grant SELECT on products, customers, and orders to
--    shop_staff.
-- b) Grant INSERT, UPDATE on orders and order_items to
--    shop_writer.
-- c) Grant USAGE, SELECT on orders_id_seq and
--    order_items_id_seq to shop_writer.
-- d) Check privileges with:
--      \dp orders
-- e) Test as shop_reader:
--      SET ROLE shop_reader;
--      SELECT count(*) FROM products;    -- should work
--      INSERT INTO products (name, category_id, price)
--        VALUES ('Test', 1, 9.99);       -- should fail
--      RESET ROLE;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: Column-level privileges
-- -------------------------------------------------------------
-- a) Grant SELECT on only (id, name, email) of customers to
--    a new role `support_agent` (LOGIN, password 'support123').
-- b) Test as support_agent:
--      SET ROLE support_agent;
--      SELECT id, name, email FROM customers LIMIT 3;  -- works?
--      -- Trick: customers has first_name, last_name, not "name".
--      -- Fix the grant to use the correct columns.
--      SELECT * FROM customers LIMIT 1;  -- should fail
--      RESET ROLE;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 4: Default privileges
-- -------------------------------------------------------------
-- a) As the student role, set default privileges so that any
--    table created by student in the public schema is
--    automatically readable by shop_staff:
--      ALTER DEFAULT PRIVILEGES FOR ROLE student IN SCHEMA public
--        GRANT SELECT ON TABLES TO shop_staff;
-- b) Create a test table:
--      CREATE TABLE test_defaults (id serial, val text);
--      INSERT INTO test_defaults (val) VALUES ('hello');
-- c) Test:
--      SET ROLE shop_reader;
--      SELECT * FROM test_defaults;  -- should work
--      RESET ROLE;
-- d) Clean up:
--      DROP TABLE test_defaults;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: Row-Level Security -- basic isolation
-- -------------------------------------------------------------
-- We will create a multi-tenant notes table.
--
-- a) Create the table:
--      CREATE TABLE notes (
--        id       SERIAL PRIMARY KEY,
--        owner    TEXT NOT NULL DEFAULT current_user,
--        content  TEXT NOT NULL
--      );
--
-- b) Insert rows as different roles:
--      INSERT INTO notes (content) VALUES ('Student note 1');
--
--      SET ROLE shop_reader;
--      INSERT INTO notes (content) VALUES ('Reader note 1');
--      RESET ROLE;
--
--      SET ROLE shop_writer;
--      INSERT INTO notes (content) VALUES ('Writer note 1');
--      RESET ROLE;
--
--    (You may need to GRANT INSERT on notes to shop_staff first.)
--
-- c) Enable RLS:
--      ALTER TABLE notes ENABLE ROW LEVEL SECURITY;
--
-- d) Create a permissive policy: each role sees only its own notes:
--      CREATE POLICY notes_own ON notes
--        USING (owner = current_user);
--
-- e) Test:
--      SET ROLE shop_reader;
--      SELECT * FROM notes;   -- should see only 'Reader note 1'
--      RESET ROLE;
--
--      -- student (table owner) still sees all rows (owner bypass)
--      SELECT * FROM notes;
--
-- f) Force RLS on the owner too:
--      ALTER TABLE notes FORCE ROW LEVEL SECURITY;
--      SELECT * FROM notes;  -- now student only sees own rows
--
-- g) Create a superuser-visible policy for admin:
--      CREATE POLICY notes_admin ON notes
--        TO student
--        USING (true);
--      SELECT * FROM notes;  -- student sees all again
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: RLS -- permissive + restrictive policies
-- -------------------------------------------------------------
-- Using the notes table from Exercise 5:
-- a) Drop the existing policies:
--      DROP POLICY notes_own ON notes;
--      DROP POLICY notes_admin ON notes;
--
-- b) Create a permissive policy: everyone can read all notes:
--      CREATE POLICY read_all ON notes FOR SELECT USING (true);
--
-- c) Create a permissive policy: users can modify their own:
--      CREATE POLICY modify_own ON notes
--        FOR ALL
--        USING (owner = current_user)
--        WITH CHECK (owner = current_user);
--
-- d) Test:
--      SET ROLE shop_reader;
--      SELECT * FROM notes;    -- sees all 3 rows (read_all)
--      DELETE FROM notes WHERE owner = 'shop_writer';  -- fails?
--      RESET ROLE;
--
-- e) Add a restrictive policy: no access on weekends:
--      CREATE POLICY weekday_only ON notes
--        AS RESTRICTIVE
--        FOR SELECT
--        USING (extract(dow FROM now()) BETWEEN 1 AND 5);
--
-- f) If today is a weekday, the SELECT still works.
--    To test the restriction, temporarily change the condition
--    to block the current day.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 7: Predefined roles
-- -------------------------------------------------------------
-- a) Create a monitoring role:
--      CREATE ROLE monitor_user LOGIN PASSWORD 'mon123';
--      GRANT pg_monitor TO monitor_user;
--
-- b) Test:
--      SET ROLE monitor_user;
--      SELECT * FROM pg_stat_activity LIMIT 3;
--      SELECT * FROM pg_stat_user_tables LIMIT 3;
--      RESET ROLE;
--
-- c) Verify that monitor_user cannot modify data:
--      SET ROLE monitor_user;
--      INSERT INTO products (name, category_id, price)
--        VALUES ('Hack', 1, 0.01);   -- should fail
--      RESET ROLE;
-- -------------------------------------------------------------




-- =============================================================
-- CLEANUP (run when you're done experimenting)
-- =============================================================
-- DROP TABLE IF EXISTS notes;
-- DROP POLICY IF EXISTS read_all ON notes;
-- DROP POLICY IF EXISTS modify_own ON notes;
-- DROP POLICY IF EXISTS weekday_only ON notes;
-- REVOKE ALL ON ALL TABLES IN SCHEMA public FROM shop_staff;
-- REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM shop_writer;
-- DROP ROLE IF EXISTS shop_reader;
-- DROP ROLE IF EXISTS shop_writer;
-- DROP ROLE IF EXISTS shop_staff;
-- DROP ROLE IF EXISTS support_agent;
-- DROP ROLE IF EXISTS monitor_user;
-- ALTER DEFAULT PRIVILEGES FOR ROLE student IN SCHEMA public
--   REVOKE SELECT ON TABLES FROM shop_staff;


-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1:
-- a) Login role with NOINHERIT:
CREATE ROLE shop_reader LOGIN PASSWORD 'read123' NOINHERIT;

-- b) Login role:
CREATE ROLE shop_writer LOGIN PASSWORD 'write123';

-- c) Group role (no login):
CREATE ROLE shop_staff NOLOGIN;

-- d) Add members:
GRANT shop_staff TO shop_reader;
GRANT shop_staff TO shop_writer;

-- e) Verify:
-- \du


-- Exercise 2:
-- a) SELECT on key tables to the group:
GRANT SELECT ON products, customers, orders TO shop_staff;

-- b) INSERT, UPDATE on orders and order_items to writer:
GRANT INSERT, UPDATE ON orders, order_items TO shop_writer;

-- c) Sequence usage for writer (needed for INSERT with SERIAL):
GRANT USAGE, SELECT ON orders_id_seq, order_items_id_seq TO shop_writer;

-- d) Check:
-- \dp orders

-- e) Test as shop_reader:
SET ROLE shop_reader;
SELECT count(*) FROM products;    -- works (via shop_staff, but need SET ROLE to inherit)
-- Note: shop_reader has NOINHERIT, so must explicitly SET ROLE
-- to use shop_staff privileges. Direct test:
-- Actually, with NOINHERIT the reader does NOT automatically get
-- shop_staff's privileges. They must do SET ROLE shop_staff first.
-- To simplify, grant SELECT directly:
RESET ROLE;
GRANT SELECT ON products, customers, orders TO shop_reader;

SET ROLE shop_reader;
SELECT count(*) FROM products;    -- works
INSERT INTO products (name, category_id, price)
  VALUES ('Test', 1, 9.99);       -- ERROR: permission denied
RESET ROLE;


-- Exercise 3:
-- a) Create the role and grant column-level SELECT:
CREATE ROLE support_agent LOGIN PASSWORD 'support123';

-- The table has first_name and last_name, not "name":
GRANT SELECT (id, first_name, last_name, email) ON customers TO support_agent;

-- b) Test:
SET ROLE support_agent;
SELECT id, first_name, last_name, email FROM customers LIMIT 3;  -- works
SELECT * FROM customers LIMIT 1;  -- ERROR: permission denied for table customers
RESET ROLE;


-- Exercise 4:
-- a) Set default privileges:
ALTER DEFAULT PRIVILEGES FOR ROLE student IN SCHEMA public
    GRANT SELECT ON TABLES TO shop_staff;

-- b) Create a test table:
CREATE TABLE test_defaults (id serial, val text);
INSERT INTO test_defaults (val) VALUES ('hello');

-- c) Test (grant directly to shop_reader since NOINHERIT):
GRANT SELECT ON test_defaults TO shop_reader;
SET ROLE shop_reader;
SELECT * FROM test_defaults;  -- works
RESET ROLE;

-- d) Clean up:
DROP TABLE test_defaults;


-- Exercise 5:
-- a) Create the table:
CREATE TABLE notes (
    id       SERIAL PRIMARY KEY,
    owner    TEXT NOT NULL DEFAULT current_user,
    content  TEXT NOT NULL
);

-- Grant INSERT to shop_staff so members can insert:
GRANT INSERT ON notes TO shop_staff;
GRANT USAGE, SELECT ON notes_id_seq TO shop_staff;
-- Also grant directly to readers/writers for NOINHERIT:
GRANT INSERT ON notes TO shop_reader, shop_writer;
GRANT USAGE, SELECT ON notes_id_seq TO shop_reader, shop_writer;

-- b) Insert rows as different roles:
INSERT INTO notes (content) VALUES ('Student note 1');

SET ROLE shop_reader;
INSERT INTO notes (content) VALUES ('Reader note 1');
RESET ROLE;

SET ROLE shop_writer;
INSERT INTO notes (content) VALUES ('Writer note 1');
RESET ROLE;

-- c) Enable RLS:
ALTER TABLE notes ENABLE ROW LEVEL SECURITY;

-- d) Create policy: each role sees only its own notes:
CREATE POLICY notes_own ON notes
    USING (owner = current_user);

-- e) Test:
SET ROLE shop_reader;
SELECT * FROM notes;   -- only 'Reader note 1'
RESET ROLE;

SELECT * FROM notes;   -- student (owner) still sees ALL (owner bypass)

-- f) Force RLS on owner:
ALTER TABLE notes FORCE ROW LEVEL SECURITY;
SELECT * FROM notes;   -- now student sees only 'Student note 1'

-- g) Admin policy for student:
CREATE POLICY notes_admin ON notes
    TO student
    USING (true);
SELECT * FROM notes;   -- student sees all 3 rows again


-- Exercise 6:
-- a) Drop existing policies:
DROP POLICY notes_own ON notes;
DROP POLICY notes_admin ON notes;

-- b) Permissive: everyone can read all:
CREATE POLICY read_all ON notes FOR SELECT USING (true);

-- c) Permissive: users can modify their own:
CREATE POLICY modify_own ON notes
    FOR ALL
    USING (owner = current_user)
    WITH CHECK (owner = current_user);

-- d) Test:
SET ROLE shop_reader;
SELECT * FROM notes;    -- sees all 3 rows (read_all)
DELETE FROM notes WHERE owner = 'shop_writer';
-- ERROR: new row violates row-level security policy / 0 rows deleted
-- The DELETE requires the USING check from modify_own to pass,
-- and owner='shop_writer' <> current_user='shop_reader', so it
-- silently deletes 0 rows (permissive policies are ORed for SELECT
-- but for DML the row must pass at least one policy's USING clause
-- for the specific command type).
RESET ROLE;

-- e) Add restrictive policy: no access on weekends:
CREATE POLICY weekday_only ON notes
    AS RESTRICTIVE
    FOR SELECT
    USING (extract(dow FROM now()) BETWEEN 1 AND 5);

-- f) If today is a weekday, SELECT still works.
--    To test the restriction, change the condition to block today:
--    DROP POLICY weekday_only ON notes;
--    CREATE POLICY weekday_only ON notes
--      AS RESTRICTIVE
--      FOR SELECT
--      USING (extract(dow FROM now()) NOT BETWEEN 1 AND 5);
--    SET ROLE shop_reader;
--    SELECT * FROM notes;  -- returns 0 rows
--    RESET ROLE;
--    -- Then restore the original:
--    DROP POLICY weekday_only ON notes;
--    CREATE POLICY weekday_only ON notes
--      AS RESTRICTIVE FOR SELECT
--      USING (extract(dow FROM now()) BETWEEN 1 AND 5);


-- Exercise 7:
-- a) Create monitoring role:
CREATE ROLE monitor_user LOGIN PASSWORD 'mon123';
GRANT pg_monitor TO monitor_user;

-- b) Test:
SET ROLE monitor_user;
SELECT * FROM pg_stat_activity LIMIT 3;
SELECT * FROM pg_stat_user_tables LIMIT 3;
RESET ROLE;

-- c) Verify cannot modify data:
SET ROLE monitor_user;
INSERT INTO products (name, category_id, price)
    VALUES ('Hack', 1, 0.01);   -- ERROR: permission denied for table products
RESET ROLE;

*/
