-- =============================================================
-- Module 09 -- PL/pgSQL Functions: Exercises
-- =============================================================
-- Work against the e-commerce sample database.
-- Write your code below each exercise description.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Simple scalar function
-- -------------------------------------------------------------
-- Create a function apply_discount(original NUMERIC, pct NUMERIC)
-- that returns the discounted price.
-- Example: apply_discount(100, 15) → 85.00
-- Then call it: SELECT apply_discount(price, 10) FROM products
-- WHERE id = 1;
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: Function with conditional logic
-- -------------------------------------------------------------
-- Create a function stock_status(product_id INT)
-- that returns TEXT:
--   'out_of_stock' if stock = 0
--   'low_stock'    if stock between 1 and 25
--   'in_stock'     if stock > 25
--   'unknown'      if the product doesn't exist
-- Use IF/ELSIF/ELSE.
-- Test: SELECT stock_status(19);  -- standing desk, stock=25
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: RETURNS TABLE
-- -------------------------------------------------------------
-- Create a function top_products_by_category(cat_id INT, n INT)
-- that returns the top N most expensive products in a category.
-- Return columns: product_name TEXT, price NUMERIC.
-- Use RETURN QUERY.
-- Test: SELECT * FROM top_products_by_category(4, 2);
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 4: Looping with RETURN NEXT
-- -------------------------------------------------------------
-- Create a function generate_date_range(start_date DATE,
-- end_date DATE) that returns a SETOF DATE.
-- Use a WHILE loop and RETURN NEXT (not generate_series).
-- Test: SELECT * FROM generate_date_range('2024-01-01',
-- '2024-01-05');
-- Should return 5 rows.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: Using FOUND and RAISE
-- -------------------------------------------------------------
-- Create a function cancel_order(p_order_id INT) RETURNS TEXT.
-- It should:
--   1. Check if the order exists and is not already cancelled
--   2. If the order doesn't exist → RAISE EXCEPTION
--   3. If already cancelled → return 'already_cancelled'
--   4. Otherwise → UPDATE status to 'cancelled' and return 'ok'
-- Use the FOUND variable.
-- Test: SELECT cancel_order(999);  -- should raise exception
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: Exception handling
-- -------------------------------------------------------------
-- Create a function safe_add_customer(
--     p_first TEXT, p_last TEXT, p_email TEXT
-- ) RETURNS TEXT.
-- It should INSERT a new customer and return 'ok'.
-- If the email already exists (unique_violation), catch the
-- exception and return 'duplicate_email' instead of crashing.
-- Test: SELECT safe_add_customer('Test', 'User', 'alice@example.com');
-- (should return 'duplicate_email')
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 7: Trigger -- auto-update search_vec
-- -------------------------------------------------------------
-- Create a trigger function update_search_vec() that
-- automatically updates products.search_vec whenever the name
-- or tags columns change.
-- It should set:
--   NEW.search_vec = to_tsvector('english',
--       NEW.name || ' ' || coalesce(array_to_string(NEW.tags, ' '), ''));
-- Attach it as a BEFORE INSERT OR UPDATE trigger on products.
-- Test by updating a product name and verifying search_vec changed.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 8: Trigger -- audit log
-- -------------------------------------------------------------
-- Create a trigger function log_order_changes() that inserts
-- a row into audit_log whenever an order is inserted, updated,
-- or deleted.
-- Use TG_OP, TG_TABLE_NAME, NEW, OLD, and to_jsonb().
-- Attach it as an AFTER trigger on orders FOR EACH ROW.
-- Test by updating an order's status, then SELECT from audit_log.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 9: Procedure with output parameter
-- -------------------------------------------------------------
-- Create a procedure summarize_customer(
--     p_customer_id INT,
--     INOUT total_orders INT DEFAULT 0,
--     INOUT total_spent NUMERIC DEFAULT 0
-- ).
-- It should calculate the total number of non-cancelled orders
-- and total amount spent by the customer.
-- Test:
--   CALL summarize_customer(1);
-- Should return the counts for Alice.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 10: DO block -- batch update
-- -------------------------------------------------------------
-- Write a DO block that loops through all products with
-- stock < 30 and raises their price by 5%.
-- For each updated product, RAISE NOTICE with the product
-- name and new price.
-- After the loop, RAISE NOTICE with the total count of
-- updated products.
-- (Do NOT create a function, just use DO $$ ... $$)
-- -------------------------------------------------------------


