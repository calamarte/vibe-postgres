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



-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1:
CREATE OR REPLACE FUNCTION apply_discount(original NUMERIC, pct NUMERIC)
RETURNS NUMERIC
LANGUAGE plpgsql AS $$
BEGIN
    RETURN ROUND(original * (1 - pct / 100.0), 2);
END;
$$;

SELECT apply_discount(price, 10) FROM products WHERE id = 1;


-- Exercise 2:
CREATE OR REPLACE FUNCTION stock_status(p_product_id INT)
RETURNS TEXT
LANGUAGE plpgsql AS $$
DECLARE
    v_stock INT;
BEGIN
    SELECT stock INTO v_stock
    FROM products
    WHERE id = p_product_id;

    IF NOT FOUND THEN
        RETURN 'unknown';
    ELSIF v_stock = 0 THEN
        RETURN 'out_of_stock';
    ELSIF v_stock <= 25 THEN
        RETURN 'low_stock';
    ELSE
        RETURN 'in_stock';
    END IF;
END;
$$;

SELECT stock_status(19);


-- Exercise 3:
CREATE OR REPLACE FUNCTION top_products_by_category(cat_id INT, n INT)
RETURNS TABLE(product_name TEXT, price NUMERIC)
LANGUAGE plpgsql AS $$
BEGIN
    RETURN QUERY
    SELECT p.name, p.price
    FROM products p
    WHERE p.category_id = cat_id
    ORDER BY p.price DESC
    LIMIT n;
END;
$$;

SELECT * FROM top_products_by_category(4, 2);


-- Exercise 4:
CREATE OR REPLACE FUNCTION generate_date_range(start_date DATE, end_date DATE)
RETURNS SETOF DATE
LANGUAGE plpgsql AS $$
DECLARE
    current DATE := start_date;
BEGIN
    WHILE current <= end_date LOOP
        RETURN NEXT current;
        current := current + 1;
    END LOOP;
    RETURN;
END;
$$;

SELECT * FROM generate_date_range('2024-01-01', '2024-01-05');


-- Exercise 5:
CREATE OR REPLACE FUNCTION cancel_order(p_order_id INT)
RETURNS TEXT
LANGUAGE plpgsql AS $$
DECLARE
    v_status TEXT;
BEGIN
    SELECT status INTO v_status
    FROM orders
    WHERE id = p_order_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order % does not exist', p_order_id;
    END IF;

    IF v_status = 'cancelled' THEN
        RETURN 'already_cancelled';
    END IF;

    UPDATE orders SET status = 'cancelled' WHERE id = p_order_id;
    RETURN 'ok';
END;
$$;

-- SELECT cancel_order(999);  -- raises exception


-- Exercise 6:
CREATE OR REPLACE FUNCTION safe_add_customer(
    p_first TEXT, p_last TEXT, p_email TEXT
)
RETURNS TEXT
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO customers (first_name, last_name, email)
    VALUES (p_first, p_last, p_email);
    RETURN 'ok';
EXCEPTION
    WHEN unique_violation THEN
        RETURN 'duplicate_email';
END;
$$;

SELECT safe_add_customer('Test', 'User', 'alice@example.com');


-- Exercise 7:
CREATE OR REPLACE FUNCTION update_search_vec()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    NEW.search_vec := to_tsvector('english',
        NEW.name || ' ' || coalesce(array_to_string(NEW.tags, ' '), ''));
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_products_search_vec
    BEFORE INSERT OR UPDATE OF name, tags ON products
    FOR EACH ROW
    EXECUTE FUNCTION update_search_vec();

-- Test:
-- UPDATE products SET name = 'Ultra Laptop Pro' WHERE id = 1;
-- SELECT name, search_vec FROM products WHERE id = 1;


-- Exercise 8:
CREATE OR REPLACE FUNCTION log_order_changes()
RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO audit_log (table_name, operation, row_id, new_data, changed_at)
        VALUES (TG_TABLE_NAME, TG_OP, NEW.id, to_jsonb(NEW), now());
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO audit_log (table_name, operation, row_id, old_data, new_data, changed_at)
        VALUES (TG_TABLE_NAME, TG_OP, NEW.id, to_jsonb(OLD), to_jsonb(NEW), now());
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO audit_log (table_name, operation, row_id, old_data, changed_at)
        VALUES (TG_TABLE_NAME, TG_OP, OLD.id, to_jsonb(OLD), now());
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$;

CREATE OR REPLACE TRIGGER trg_orders_audit
    AFTER INSERT OR UPDATE OR DELETE ON orders
    FOR EACH ROW
    EXECUTE FUNCTION log_order_changes();

-- Test:
-- UPDATE orders SET status = 'shipped' WHERE id = 1;
-- SELECT * FROM audit_log ORDER BY changed_at DESC LIMIT 1;


-- Exercise 9:
CREATE OR REPLACE PROCEDURE summarize_customer(
    p_customer_id INT,
    INOUT total_orders INT DEFAULT 0,
    INOUT total_spent NUMERIC DEFAULT 0
)
LANGUAGE plpgsql AS $$
BEGIN
    SELECT COUNT(*), COALESCE(SUM(total), 0)
    INTO total_orders, total_spent
    FROM orders
    WHERE customer_id = p_customer_id
      AND status <> 'cancelled';
END;
$$;

CALL summarize_customer(1);


-- Exercise 10:
DO $$
DECLARE
    rec RECORD;
    v_count INT := 0;
BEGIN
    FOR rec IN
        SELECT id, name, price FROM products WHERE stock < 30
    LOOP
        UPDATE products
        SET price = ROUND(price * 1.05, 2)
        WHERE id = rec.id;

        RAISE NOTICE 'Updated %: new price = %', rec.name, ROUND(rec.price * 1.05, 2);
        v_count := v_count + 1;
    END LOOP;

    RAISE NOTICE 'Total products updated: %', v_count;
END;
$$;

*/
