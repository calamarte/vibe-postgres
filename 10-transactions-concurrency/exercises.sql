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


