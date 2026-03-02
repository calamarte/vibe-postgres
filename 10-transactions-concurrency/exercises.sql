-- =============================================================
-- Module 10 -- Transactions and Concurrency: Exercises
-- =============================================================
-- Work against the e-commerce sample database.
-- Some exercises require TWO concurrent sessions (psql windows).
-- Write your code below each exercise description.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Basic transaction
-- -------------------------------------------------------------
-- Write a transaction that transfers $50 from customer 1's
-- first order total to customer 2's first order total.
-- Steps:
--   1. BEGIN
--   2. UPDATE order for customer 1 (id=1): subtract 50 from total
--   3. UPDATE order for customer 2 (id=4): add 50 to total
--   4. COMMIT
-- Verify the totals changed with a SELECT before and after.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: Rollback and savepoints
-- -------------------------------------------------------------
-- Write a transaction that:
--   1. Inserts a new customer ('Test', 'Rollback', 'test@rollback.com')
--   2. Creates a SAVEPOINT sp1
--   3. Inserts another customer ('Bad', 'Data', 'bad@data.com')
--   4. Rolls back to sp1 (undoing the second insert)
--   5. COMMITs
-- After the transaction, verify that only the first customer
-- was inserted. Then DELETE the test customer.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: Read Committed behaviour
-- -------------------------------------------------------------
-- This exercise requires TWO psql sessions.
-- Session A:
--   BEGIN;
--   SELECT stock FROM products WHERE id = 1;
--
-- Session B:
--   UPDATE products SET stock = stock + 100 WHERE id = 1;
--   (auto-commits)
--
-- Session A:
--   SELECT stock FROM products WHERE id = 1;
--   -- Does it see the change from Session B?
--   COMMIT;
--
-- Write the commands for both sessions and explain the result
-- as a SQL comment.
-- (Reset: UPDATE products SET stock = stock - 100 WHERE id = 1;)
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 4: Repeatable Read behaviour
-- -------------------------------------------------------------
-- Repeat Exercise 3, but start Session A with:
--   BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
--
-- Does Session A see the change from Session B on the second
-- SELECT? Explain why as a SQL comment.
-- (Reset the stock value after the test.)
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: Concurrent update conflict
-- -------------------------------------------------------------
-- Session A:
--   BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
--   SELECT total FROM orders WHERE id = 1;
--
-- Session B:
--   UPDATE orders SET total = total + 10 WHERE id = 1;
--   (auto-commits)
--
-- Session A:
--   UPDATE orders SET total = total + 20 WHERE id = 1;
--   -- What happens? Write the error message as a comment.
--   ROLLBACK;
--
-- (Reset: UPDATE orders SET total = total - 10 WHERE id = 1;)
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: Row-level locks with FOR UPDATE
-- -------------------------------------------------------------
-- Write a query that selects a pending order and locks it for
-- processing (using FOR UPDATE), then updates its status to
-- 'processing'.
-- Use a single transaction.
-- Then write a second version using SKIP LOCKED to demonstrate
-- how a second worker would skip already-locked rows.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 7: Advisory locks
-- -------------------------------------------------------------
-- Simulate a singleton job using advisory locks:
--   1. Try to acquire advisory lock with key 99999
--      (use pg_try_advisory_lock)
--   2. If acquired (returns true), RAISE NOTICE 'Job started'
--      (use a DO block)
--   3. Release the lock with pg_advisory_unlock
-- Then test that a second call in a concurrent session would
-- return false while the first holds the lock.
-- Write the DO block and explain the behaviour.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 8: Deadlock demonstration
-- -------------------------------------------------------------
-- Create a deadlock scenario using two sessions and the orders
-- table:
-- Session A:
--   BEGIN;
--   UPDATE orders SET total = total + 1 WHERE id = 1;
--
-- Session B:
--   BEGIN;
--   UPDATE orders SET total = total + 1 WHERE id = 2;
--
-- Session A:
--   UPDATE orders SET total = total + 1 WHERE id = 2;  -- waits
--
-- Session B:
--   UPDATE orders SET total = total + 1 WHERE id = 1;  -- deadlock!
--
-- Write the commands and paste the deadlock error as a comment.
-- Then show how to prevent this deadlock by using consistent
-- ordering (always update the lower id first).
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 9: Monitor locks with pg_locks
-- -------------------------------------------------------------
-- Write a query that shows all current locks held by active
-- transactions (excluding your own backend).
-- Return: pid, locktype, relation (cast to regclass),
--   mode, granted.
-- Filter out locks on system catalogs (relation IS NULL
-- or relation::regclass::text NOT LIKE 'pg_%').
-- Order by pid, relation.
-- (Test it while another session holds a lock.)
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 10: Lock timeout
-- -------------------------------------------------------------
-- Session A:
--   BEGIN;
--   LOCK TABLE products IN EXCLUSIVE MODE;
--   -- (don't commit yet)
--
-- Session B:
--   SET lock_timeout = '3s';
--   SELECT * FROM products WHERE id = 1 FOR UPDATE;
--   -- What happens after 3 seconds?
--
-- Write the commands and the expected error as a comment.
-- Then show how to handle this with a PL/pgSQL exception
-- block that catches lock_not_available.
-- Clean up: Session A does ROLLBACK.
-- -------------------------------------------------------------




-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1:
-- Check totals before
SELECT id, customer_id, total FROM orders WHERE id IN (1, 4);

BEGIN;
  UPDATE orders SET total = total - 50 WHERE id = 1;
  UPDATE orders SET total = total + 50 WHERE id = 4;
COMMIT;

-- Check totals after
SELECT id, customer_id, total FROM orders WHERE id IN (1, 4);


-- Exercise 2:
BEGIN;
  INSERT INTO customers (first_name, last_name, email)
  VALUES ('Test', 'Rollback', 'test@rollback.com');

  SAVEPOINT sp1;

  INSERT INTO customers (first_name, last_name, email)
  VALUES ('Bad', 'Data', 'bad@data.com');

  ROLLBACK TO sp1;
COMMIT;

-- Verify only the first insert survived
SELECT * FROM customers WHERE email IN ('test@rollback.com', 'bad@data.com');

-- Clean up
DELETE FROM customers WHERE email = 'test@rollback.com';


-- Exercise 3:
-- Session A:
BEGIN;
SELECT stock FROM products WHERE id = 1;

-- Session B (separate psql window):
UPDATE products SET stock = stock + 100 WHERE id = 1;

-- Session A:
SELECT stock FROM products WHERE id = 1;
-- Under READ COMMITTED (the default), Session A SEES the change
-- made by Session B, because each statement in READ COMMITTED
-- gets a fresh snapshot. The second SELECT returns stock + 100.
COMMIT;

-- Reset:
UPDATE products SET stock = stock - 100 WHERE id = 1;


-- Exercise 4:
-- Session A:
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT stock FROM products WHERE id = 1;

-- Session B (separate psql window):
UPDATE products SET stock = stock + 100 WHERE id = 1;

-- Session A:
SELECT stock FROM products WHERE id = 1;
-- Under REPEATABLE READ, Session A does NOT see the change.
-- The snapshot is taken at the start of the first statement in
-- the transaction and remains fixed for its entire duration.
-- The second SELECT returns the same original stock value.
COMMIT;

-- Reset:
UPDATE products SET stock = stock - 100 WHERE id = 1;


-- Exercise 5:
-- Session A:
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ;
SELECT total FROM orders WHERE id = 1;

-- Session B:
UPDATE orders SET total = total + 10 WHERE id = 1;

-- Session A:
UPDATE orders SET total = total + 20 WHERE id = 1;
-- ERROR:  could not serialize access due to concurrent update
-- In REPEATABLE READ, if another transaction has already committed
-- a change to a row we want to update, PostgreSQL raises a
-- serialization error instead of silently applying the update
-- on the new version (which READ COMMITTED would do).
ROLLBACK;

-- Reset:
UPDATE orders SET total = total - 10 WHERE id = 1;


-- Exercise 6:
-- Version 1: SELECT ... FOR UPDATE
BEGIN;
  SELECT id, customer_id, total
  FROM orders
  WHERE status = 'pending'
  ORDER BY placed_at
  LIMIT 1
  FOR UPDATE;

  -- Assuming the selected order id is stored/known (e.g., id = X):
  UPDATE orders SET status = 'processing' WHERE id = (
    SELECT id FROM orders
    WHERE status = 'pending'
    ORDER BY placed_at
    LIMIT 1
    FOR UPDATE
  );
COMMIT;

-- Version 2: SKIP LOCKED (a second worker skips locked rows)
BEGIN;
  UPDATE orders SET status = 'processing' WHERE id = (
    SELECT id FROM orders
    WHERE status = 'pending'
    ORDER BY placed_at
    LIMIT 1
    FOR UPDATE SKIP LOCKED
  );
COMMIT;


-- Exercise 7:
DO $$
BEGIN
  IF pg_try_advisory_lock(99999) THEN
    RAISE NOTICE 'Job started — advisory lock 99999 acquired';
    -- ... do work here ...
    PERFORM pg_advisory_unlock(99999);
    RAISE NOTICE 'Job finished — advisory lock released';
  ELSE
    RAISE NOTICE 'Job already running — skipping';
  END IF;
END;
$$;

-- In a concurrent session, while the lock is held:
-- SELECT pg_try_advisory_lock(99999);
-- Returns: false
-- The advisory lock is application-level; PostgreSQL doesn't enforce
-- any table/row lock, but cooperating processes check the lock to
-- avoid duplicate work.


-- Exercise 8:
-- Session A:
BEGIN;
UPDATE orders SET total = total + 1 WHERE id = 1;

-- Session B:
BEGIN;
UPDATE orders SET total = total + 1 WHERE id = 2;

-- Session A:
UPDATE orders SET total = total + 1 WHERE id = 2;   -- waits for Session B

-- Session B:
UPDATE orders SET total = total + 1 WHERE id = 1;   -- DEADLOCK!
-- ERROR:  deadlock detected
-- DETAIL:  Process X waits for ShareLock on transaction Y; blocked by process Z.
--          Process Z waits for ShareLock on transaction W; blocked by process X.

-- Both sessions: ROLLBACK;

-- Prevention: always lock rows in consistent order (lower id first)
-- Session A:
BEGIN;
UPDATE orders SET total = total + 1 WHERE id = 1;
UPDATE orders SET total = total + 1 WHERE id = 2;
COMMIT;

-- Session B:
BEGIN;
UPDATE orders SET total = total + 1 WHERE id = 1;   -- waits (no deadlock)
UPDATE orders SET total = total + 1 WHERE id = 2;
COMMIT;


-- Exercise 9:
SELECT
    pl.pid,
    pl.locktype,
    pl.relation::regclass,
    pl.mode,
    pl.granted
FROM pg_locks pl
JOIN pg_stat_activity psa ON pl.pid = psa.pid
WHERE pl.pid <> pg_backend_pid()
  AND (pl.relation IS NULL
       OR pl.relation::regclass::text NOT LIKE 'pg_%')
ORDER BY pl.pid, pl.relation;


-- Exercise 10:
-- Session A:
BEGIN;
LOCK TABLE products IN EXCLUSIVE MODE;
-- (don't commit)

-- Session B:
SET lock_timeout = '3s';
SELECT * FROM products WHERE id = 1 FOR UPDATE;
-- After 3 seconds:
-- ERROR:  canceling statement due to lock timeout

-- PL/pgSQL handler for lock_not_available:
DO $$
BEGIN
  SET lock_timeout = '3s';
  PERFORM * FROM products WHERE id = 1 FOR UPDATE;
  RAISE NOTICE 'Lock acquired, proceeding with update';
EXCEPTION
  WHEN lock_not_available THEN
    RAISE NOTICE 'Could not acquire lock within timeout — retrying later';
END;
$$;

-- Clean up: Session A does ROLLBACK;

*/
