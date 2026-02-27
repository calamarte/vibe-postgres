# Module 09 -- PL/pgSQL Functions and Procedures

PL/pgSQL is PostgreSQL's built-in procedural language. It lets you write
server-side logic -- functions, procedures, and triggers -- that runs inside
the database engine. No round trips, no client-side coordination.

> **Reference:** <https://www.postgresql.org/docs/18/plpgsql.html>

---

## 1. Why PL/pgSQL?

- **Reduce round trips:** complex logic runs in one call
- **Encapsulate business rules:** logic lives next to the data
- **Triggers:** react to data changes automatically
- **Reuse:** one function, many callers (SQL, apps, other functions)

---

## 2. Block Structure

PL/pgSQL is a **block-structured** language. Every function body is a block:

```sql
[ <<label>> ]
[ DECLARE
    -- variable declarations
]
BEGIN
    -- statements
END [ label ];
```

- Every statement ends with `;`
- `BEGIN`/`END` are **grouping** keywords, NOT transaction control
- Blocks can be nested (subblocks)

```sql
CREATE FUNCTION example() RETURNS void AS $$
DECLARE
    x int := 10;
BEGIN
    RAISE NOTICE 'x = %', x;          -- prints 10

    DECLARE
        x int := 99;                   -- shadows outer x
    BEGIN
        RAISE NOTICE 'inner x = %', x; -- prints 99
    END;

    RAISE NOTICE 'x again = %', x;    -- prints 10
END;
$$ LANGUAGE plpgsql;
```

**Dollar quoting** (`$$`) avoids having to escape single quotes inside the
body. You can also use tagged dollar quoting (`$fn$...$fn$`).

---

## 3. Variables and Declarations

### Basic declarations

```sql
DECLARE
    counter     INT := 0;
    name        TEXT;
    price       NUMERIC(10,2) NOT NULL := 0.00;
    is_active   BOOLEAN DEFAULT true;
    created     TIMESTAMPTZ := now();
```

### Type copying with %TYPE and %ROWTYPE

```sql
DECLARE
    prod_price  products.price%TYPE;          -- same type as products.price
    prod_row    products%ROWTYPE;             -- entire row of products table
    cust        RECORD;                       -- untyped, assigned dynamically
```

`%TYPE` copies the column's type. `%ROWTYPE` creates a composite matching the
table's row structure. `RECORD` is flexible -- its structure is set the first
time you assign to it.

### Constants

```sql
DECLARE
    tax_rate CONSTANT NUMERIC := 0.21;
```

---

## 4. Basic Statements

### Assignment

```sql
counter := counter + 1;
full_name := first || ' ' || last;
```

### Executing SQL

Any SQL command can appear as a statement. Results are discarded unless you
capture them:

```sql
-- DML with no result capture
UPDATE products SET stock = stock - 1 WHERE id = product_id;

-- Capture a single-row result with INTO
SELECT price INTO prod_price FROM products WHERE id = product_id;

-- INTO STRICT: raises error if not exactly one row
SELECT price INTO STRICT prod_price FROM products WHERE id = product_id;
```

### The FOUND variable

After each SQL command, `FOUND` is set to `TRUE` if the command affected or
returned at least one row:

```sql
UPDATE orders SET status = 'cancelled' WHERE id = order_id;
IF NOT FOUND THEN
    RAISE EXCEPTION 'Order % not found', order_id;
END IF;
```

### Dynamic SQL with EXECUTE

```sql
EXECUTE 'SELECT count(*) FROM ' || quote_ident(table_name) INTO row_count;

-- With parameters (safer, avoids SQL injection)
EXECUTE 'SELECT count(*) FROM products WHERE price > $1' INTO cnt USING min_price;
```

Always use `USING` or `quote_ident`/`quote_literal`/`format` to prevent SQL
injection in dynamic queries.

---

## 5. Control Flow

### IF / ELSIF / ELSE

```sql
IF quantity = 0 THEN
    status := 'out_of_stock';
ELSIF quantity < 10 THEN
    status := 'low_stock';
ELSE
    status := 'in_stock';
END IF;
```

### CASE

```sql
-- Simple CASE
CASE status
    WHEN 'pending' THEN
        label := 'Awaiting processing';
    WHEN 'shipped', 'delivered' THEN
        label := 'On its way';
    ELSE
        label := 'Unknown';
END CASE;

-- Searched CASE
CASE
    WHEN price < 50 THEN tier := 'budget';
    WHEN price < 200 THEN tier := 'mid';
    ELSE tier := 'premium';
END CASE;
```

### Simple LOOP

Repeats until `EXIT` or `RETURN`:

```sql
LOOP
    counter := counter + 1;
    EXIT WHEN counter >= 10;
END LOOP;
```

### WHILE

```sql
WHILE counter < 10 LOOP
    counter := counter + 1;
END LOOP;
```

### FOR (integer range)

```sql
FOR i IN 1..10 LOOP
    RAISE NOTICE 'i = %', i;
END LOOP;

FOR i IN REVERSE 10..1 BY 2 LOOP
    -- 10, 8, 6, 4, 2
END LOOP;
```

### FOR (query results)

```sql
FOR rec IN SELECT id, name FROM products WHERE stock < 10 LOOP
    RAISE NOTICE 'Low stock: % (%)', rec.name, rec.id;
END LOOP;
```

### FOREACH (arrays)

```sql
DECLARE
    tag TEXT;
BEGIN
    FOREACH tag IN ARRAY product_tags LOOP
        RAISE NOTICE 'Tag: %', tag;
    END LOOP;
END;
```

### EXIT and CONTINUE

```sql
<<outer>>
FOR i IN 1..10 LOOP
    FOR j IN 1..10 LOOP
        EXIT outer WHEN i * j > 50;   -- exits both loops
        CONTINUE WHEN j % 2 = 0;       -- skip even j
        -- process odd j values...
    END LOOP;
END LOOP;
```

---

## 6. Return Types

### Scalar return

```sql
CREATE FUNCTION add_tax(amount NUMERIC) RETURNS NUMERIC AS $$
BEGIN
    RETURN amount * 1.21;
END;
$$ LANGUAGE plpgsql;

SELECT add_tax(100);  -- 121.00
```

### Output parameters (alternative to RETURNS)

```sql
CREATE FUNCTION get_stats(
    OUT min_price NUMERIC,
    OUT max_price NUMERIC,
    OUT avg_price NUMERIC
) AS $$
BEGIN
    SELECT MIN(price), MAX(price), AVG(price)
    INTO min_price, max_price, avg_price
    FROM products;
END;
$$ LANGUAGE plpgsql;

SELECT * FROM get_stats();
```

### RETURNS TABLE

```sql
CREATE FUNCTION products_in_category(cat_id INT)
RETURNS TABLE(product_name TEXT, product_price NUMERIC) AS $$
BEGIN
    RETURN QUERY
        SELECT name, price FROM products WHERE category_id = cat_id;
END;
$$ LANGUAGE plpgsql;

SELECT * FROM products_in_category(2);
```

### RETURNS SETOF

```sql
CREATE FUNCTION cheap_products(max_price NUMERIC)
RETURNS SETOF products AS $$
BEGIN
    RETURN QUERY SELECT * FROM products WHERE price <= max_price;
END;
$$ LANGUAGE plpgsql;

SELECT name, price FROM cheap_products(50);
```

### RETURN NEXT (row-by-row)

```sql
CREATE FUNCTION fibonacci(n INT)
RETURNS TABLE(position INT, value BIGINT) AS $$
DECLARE
    a BIGINT := 0;
    b BIGINT := 1;
    temp BIGINT;
BEGIN
    FOR i IN 1..n LOOP
        position := i;
        value := a;
        RETURN NEXT;          -- appends current row to result
        temp := a + b;
        a := b;
        b := temp;
    END LOOP;
END;
$$ LANGUAGE plpgsql;

SELECT * FROM fibonacci(10);
```

---

## 7. RAISE -- Errors and Messages

```sql
RAISE level 'format string', expression [, ...];
```

| Level | Effect |
|-------|--------|
| `DEBUG` | Only visible with client_min_messages = debug |
| `LOG` | Written to server log |
| `INFO` | Sent to client |
| `NOTICE` | Sent to client (default for psql) |
| `WARNING` | Sent to client |
| `EXCEPTION` | **Aborts the current transaction** |

```sql
-- Simple notice
RAISE NOTICE 'Processing order %', order_id;

-- Warning
RAISE WARNING 'Stock is low for product %', prod_id;

-- Exception (aborts transaction)
RAISE EXCEPTION 'Order % not found', order_id
    USING HINT = 'Check the order ID and try again',
          ERRCODE = 'P0002';
```

### ASSERT (debugging)

```sql
ASSERT quantity > 0, 'quantity must be positive';
```

Assertions are disabled by default in production (`plpgsql.check_asserts`).

---

## 8. Exception Handling

```sql
BEGIN
    INSERT INTO orders (...) VALUES (...);
EXCEPTION
    WHEN unique_violation THEN
        RAISE NOTICE 'Duplicate order, skipping';
    WHEN foreign_key_violation THEN
        RAISE NOTICE 'Invalid reference';
    WHEN OTHERS THEN
        RAISE NOTICE 'Unexpected error: % %', SQLSTATE, SQLERRM;
END;
```

When an exception is caught:
- All database changes within the block are **rolled back**
- Local variable values are **preserved**
- Execution continues in the handler

**Performance note:** blocks with `EXCEPTION` set up an implicit savepoint,
which has overhead. Only use `EXCEPTION` where you truly need error recovery.

### GET STACKED DIAGNOSTICS

```sql
EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS
        err_msg  = MESSAGE_TEXT,
        err_detail = PG_EXCEPTION_DETAIL,
        err_context = PG_EXCEPTION_CONTEXT;
    RAISE WARNING 'Error: %, Detail: %', err_msg, err_detail;
END;
```

---

## 9. Procedures (PostgreSQL 11+)

Procedures are like functions but:
- Called with `CALL` instead of `SELECT`
- Can manage **transactions** (`COMMIT`/`ROLLBACK` inside the body)
- Have no return value (use `INOUT` parameters for output)

```sql
CREATE PROCEDURE archive_old_orders(cutoff_date DATE) AS $$
DECLARE
    batch_size INT := 1000;
    moved INT;
BEGIN
    LOOP
        WITH deleted AS (
            DELETE FROM orders
            WHERE placed_at < cutoff_date AND status = 'delivered'
            LIMIT batch_size
            RETURNING *
        )
        INSERT INTO orders_archive SELECT * FROM deleted;

        GET DIAGNOSTICS moved = ROW_COUNT;
        EXIT WHEN moved = 0;

        COMMIT;   -- commit each batch (only in procedures!)
        RAISE NOTICE 'Archived % rows', moved;
    END LOOP;
END;
$$ LANGUAGE plpgsql;

CALL archive_old_orders('2023-01-01');
```

---

## 10. Triggers

A trigger function is a special PL/pgSQL function that returns `TRIGGER`:

```sql
CREATE FUNCTION audit_order_changes() RETURNS TRIGGER AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO audit_log (table_name, operation, row_id, new_data)
        VALUES (TG_TABLE_NAME, TG_OP, NEW.id, to_jsonb(NEW));
        RETURN NEW;

    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO audit_log (table_name, operation, row_id, old_data, new_data)
        VALUES (TG_TABLE_NAME, TG_OP, NEW.id, to_jsonb(OLD), to_jsonb(NEW));
        RETURN NEW;

    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO audit_log (table_name, operation, row_id, old_data)
        VALUES (TG_TABLE_NAME, TG_OP, OLD.id, to_jsonb(OLD));
        RETURN OLD;
    END IF;
END;
$$ LANGUAGE plpgsql;
```

### Trigger special variables

| Variable | Description |
|----------|-------------|
| `NEW` | The new row (INSERT/UPDATE) |
| `OLD` | The old row (UPDATE/DELETE) |
| `TG_OP` | `'INSERT'`, `'UPDATE'`, `'DELETE'`, or `'TRUNCATE'` |
| `TG_TABLE_NAME` | Name of the table the trigger fired on |
| `TG_WHEN` | `'BEFORE'` or `'AFTER'` |
| `TG_LEVEL` | `'ROW'` or `'STATEMENT'` |

### Attaching a trigger

```sql
CREATE TRIGGER orders_audit
    AFTER INSERT OR UPDATE OR DELETE ON orders
    FOR EACH ROW
    EXECUTE FUNCTION audit_order_changes();
```

### Trigger timing

| Timing | When it runs | Can modify data? |
|--------|-------------|:----------------:|
| `BEFORE` | Before the operation | Yes (modify NEW) |
| `AFTER` | After the operation | No |
| `INSTEAD OF` | Replaces the operation (views only) | N/A |

A `BEFORE` trigger can modify `NEW` to change what gets written, or return
`NULL` to cancel the operation entirely.

---

## 11. DO Blocks -- Anonymous Code

Run PL/pgSQL without creating a function:

```sql
DO $$
DECLARE
    rec RECORD;
BEGIN
    FOR rec IN SELECT id, name FROM products WHERE stock = 0 LOOP
        RAISE NOTICE 'Out of stock: %', rec.name;
    END LOOP;
END;
$$;
```

Useful for one-off scripts, migrations, and ad-hoc data fixes.

---

## Summary

| Concept | Syntax | Purpose |
|---------|--------|---------|
| Function | `CREATE FUNCTION ... RETURNS type` | Reusable logic, callable from SQL |
| Procedure | `CREATE PROCEDURE ...` | Transaction control, CALL syntax |
| Trigger | `CREATE FUNCTION ... RETURNS TRIGGER` | React to data changes |
| DO block | `DO $$ ... $$` | Anonymous one-off code |
| RETURNS TABLE | `RETURNS TABLE(col type, ...)` | Return multiple columns/rows |
| RETURN QUERY | `RETURN QUERY SELECT ...` | Return a query result set |
| EXCEPTION | `BEGIN ... EXCEPTION WHEN ... THEN ...` | Error handling with rollback |
| RAISE | `RAISE NOTICE/EXCEPTION ...` | Messages and errors |

---

## Further Reading

- [PostgreSQL 18 -- PL/pgSQL](https://www.postgresql.org/docs/18/plpgsql.html)
- [PostgreSQL 18 -- Control Structures](https://www.postgresql.org/docs/18/plpgsql-control-structures.html)
- [PostgreSQL 18 -- Trigger Functions](https://www.postgresql.org/docs/18/plpgsql-trigger.html)
- [PostgreSQL 18 -- CREATE FUNCTION](https://www.postgresql.org/docs/18/sql-createfunction.html)
- [PostgreSQL 18 -- CREATE PROCEDURE](https://www.postgresql.org/docs/18/sql-createprocedure.html)
- [PostgreSQL 18 -- CREATE TRIGGER](https://www.postgresql.org/docs/18/sql-createtrigger.html)
