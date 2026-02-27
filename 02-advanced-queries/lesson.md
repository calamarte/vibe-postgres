# Module 02 -- Advanced Queries

## Prerequisites

You should be comfortable with basic `SELECT`, `WHERE`, `JOIN`, `GROUP BY`, and
aggregate functions before starting this module. All examples use the course
e-commerce database (see `init/00-sample-data.sql`).

---

## 1. Subqueries

A **subquery** is a `SELECT` statement nested inside another statement. PostgreSQL
supports three flavours depending on the shape of the result they return.

### 1.1 Scalar subqueries

A scalar subquery returns exactly **one row, one column**. You can use it anywhere
a single value is expected.

```sql
-- Product whose price equals the global maximum
SELECT name, price
FROM   products
WHERE  price = (SELECT MAX(price) FROM products);
```

Scalar subqueries also work in the `SELECT` list:

```sql
SELECT name,
       price,
       price - (SELECT AVG(price) FROM products) AS diff_from_avg
FROM   products;
```

If the subquery returns more than one row, PostgreSQL raises an error at runtime.

### 1.2 Row subqueries

A row subquery returns **one row with multiple columns**. Compare entire rows
using row constructor syntax:

```sql
SELECT *
FROM   order_items
WHERE  (product_id, unit_price) = (
           SELECT id, price
           FROM   products
           WHERE  name = 'MacBook Pro 16"'
       );
```

### 1.3 Table subqueries (derived tables)

A table subquery returns **multiple rows and columns**. Use it in the `FROM`
clause with a mandatory alias:

```sql
SELECT cat_name, avg_price
FROM   (
           SELECT c.name AS cat_name,
                  AVG(p.price) AS avg_price
           FROM   products p
           JOIN   categories c ON c.id = p.category_id
           GROUP  BY c.name
       ) AS category_stats
WHERE  avg_price > 100;
```

### 1.4 Correlated subqueries

A correlated subquery references a column from the outer query, so PostgreSQL
re-evaluates it **for every row** of the outer query.

```sql
-- Products priced above the average for their own category
SELECT p.name, p.price, p.category_id
FROM   products p
WHERE  p.price > (
           SELECT AVG(p2.price)
           FROM   products p2
           WHERE  p2.category_id = p.category_id   -- correlation
       );
```

Correlated subqueries are powerful but can be expensive. The planner sometimes
rewrites them as joins internally -- check with `EXPLAIN`.

### 1.5 EXISTS vs IN -- performance considerations

Both achieve similar filtering but behave differently.

**`IN` with a subquery:**

```sql
SELECT c.first_name, c.last_name
FROM   customers c
WHERE  c.id IN (SELECT o.customer_id FROM orders o);
```

**`EXISTS` with a correlated subquery:**

```sql
SELECT c.first_name, c.last_name
FROM   customers c
WHERE  EXISTS (
           SELECT 1 FROM orders o
           WHERE  o.customer_id = c.id
       );
```

Key differences:

| Aspect | `IN` | `EXISTS` |
|--------|------|----------|
| NULL handling | `x IN (1, NULL)` returns `NULL` when x is not 1, which can suppress rows. | Not affected -- checks for row existence only. |
| Short-circuit | The subquery may be fully materialised. | Stops scanning as soon as the first match is found. |
| Best for | Small, distinct result sets. | Large subqueries or when an index exists on the correlated column. |

In modern PostgreSQL (including 18), the optimiser often transforms `IN` into a
semi-join, making the two forms equivalent in many cases. When in doubt, test
both with `EXPLAIN ANALYZE`.

---

## 2. Common Table Expressions (CTEs)

### 2.1 The WITH clause

A CTE defines a **named temporary result set** scoped to a single statement.
It improves readability by letting you break complex queries into logical steps.

```sql
WITH active_customers AS (
    SELECT DISTINCT customer_id
    FROM   orders
    WHERE  status NOT IN ('cancelled')
)
SELECT c.first_name, c.last_name, c.email
FROM   customers c
JOIN   active_customers ac ON ac.customer_id = c.id;
```

### 2.2 Multiple CTEs

Chain as many CTEs as you need, separated by commas. Later CTEs can reference
earlier ones:

```sql
WITH monthly_revenue AS (
    SELECT date_trunc('month', placed_at) AS month,
           SUM(total) AS revenue
    FROM   orders
    WHERE  status <> 'cancelled'
    GROUP  BY 1
),
revenue_with_growth AS (
    SELECT month,
           revenue,
           LAG(revenue) OVER (ORDER BY month) AS prev_month,
           revenue - LAG(revenue) OVER (ORDER BY month) AS growth
    FROM   monthly_revenue
)
SELECT to_char(month, 'YYYY-MM') AS month,
       revenue,
       prev_month,
       growth,
       CASE WHEN prev_month > 0
            THEN ROUND(growth / prev_month * 100, 1)
       END AS growth_pct
FROM   revenue_with_growth
ORDER  BY month;
```

### 2.3 CTE materialisation

By default PostgreSQL decides whether to **inline** the CTE into the outer
query (allowing predicate push-down and index usage) or to **materialise** it
(execute once, store the result, read from temp storage).

The heuristic is:

* If the CTE is referenced **once** and is not recursive, PostgreSQL inlines it.
* If it is referenced **more than once**, PostgreSQL materialises it.

You can override this behaviour explicitly:

```sql
-- Force materialisation: useful when a CTE is expensive and referenced many times
WITH expensive AS MATERIALIZED (
    SELECT product_id, AVG(rating) AS avg_rating
    FROM   reviews
    GROUP  BY product_id
)
SELECT * FROM expensive e1
JOIN   expensive e2 ON e1.product_id <> e2.product_id
WHERE  e1.avg_rating > e2.avg_rating;
```

```sql
-- Force inlining: allows the planner to push WHERE conditions into the CTE
WITH all_products AS NOT MATERIALIZED (
    SELECT * FROM products
)
SELECT * FROM all_products WHERE id = 5;   -- can use the PK index
```

**Tip:** `EXPLAIN` output shows `CTE Scan` when a CTE is materialised.
If you see one and performance is poor, try `NOT MATERIALIZED`.

---

## 3. LATERAL joins

### 3.1 The problem LATERAL solves

In a regular join, each side of the join cannot reference columns from the
other side. A `LATERAL` subquery in `FROM` **can** reference columns from
preceding `FROM` items -- essentially a correlated subquery that returns a set.

Without `LATERAL`, getting the "top-N per group" requires window functions or
self-joins. With `LATERAL`, the intent is explicit:

```sql
-- Top 3 most expensive products per category
SELECT c.name AS category,
       t.name AS product,
       t.price
FROM   categories c
JOIN   LATERAL (
           SELECT p.name, p.price
           FROM   products p
           WHERE  p.category_id = c.id
           ORDER  BY p.price DESC
           LIMIT  3
       ) AS t ON true
ORDER  BY c.name, t.price DESC;
```

For each row from `categories`, the lateral subquery runs and returns up to
3 products. This is the classic "top-N per group" pattern.

### 3.2 LATERAL with LEFT JOIN

If a category has no products and you still want to see it in the results, use
`LEFT JOIN LATERAL ... ON true`:

```sql
SELECT c.name AS category,
       t.name AS product,
       t.price
FROM   categories c
LEFT   JOIN LATERAL (
           SELECT p.name, p.price
           FROM   products p
           WHERE  p.category_id = c.id
           ORDER  BY p.price DESC
           LIMIT  3
       ) AS t ON true
ORDER  BY c.name, t.price DESC NULLS LAST;
```

Categories with no products appear once with `NULL` product columns.

### 3.3 Practical use cases

* **Top-N per group** -- as shown above.
* **Calling set-returning functions** with arguments from another table.
* **Unpacking arrays/JSONB** per row -- e.g., `LATERAL unnest(p.tags)`.
* **Dependent pagination** -- fetch the next page of child rows for each parent.

```sql
-- Unnest tags per product using LATERAL
SELECT p.name, tag
FROM   products p,
       LATERAL unnest(p.tags) AS tag
WHERE  tag LIKE '%book%';
```

Note: the comma-separated form `FROM a, LATERAL (...)` is equivalent to
`FROM a CROSS JOIN LATERAL (...)`.

---

## 4. Set operations deep dive

Set operations combine the results of two or more `SELECT` statements. Both
sides must return the **same number of columns** with compatible types.

### 4.1 UNION and UNION ALL

```sql
-- Distinct emails from customers and a literal list
SELECT email FROM customers
UNION
SELECT 'support@example.com';
```

`UNION` removes duplicates (expensive -- requires a sort or hash).
`UNION ALL` keeps all rows and is faster.

**Rule of thumb:** use `UNION ALL` unless you specifically need deduplication.

### 4.2 INTERSECT and INTERSECT ALL

Returns rows present in **both** result sets.

```sql
-- Customers who placed orders AND left reviews
SELECT customer_id FROM orders
INTERSECT
SELECT customer_id FROM reviews;
```

`INTERSECT ALL` preserves duplicates: if customer_id 1 appears 3 times in the
first set and 2 times in the second, the result contains it 2 times.

### 4.3 EXCEPT and EXCEPT ALL

Returns rows from the first set that are **not** in the second.

```sql
-- Product IDs that have been ordered but never reviewed
SELECT DISTINCT product_id FROM order_items
EXCEPT
SELECT product_id FROM reviews;
```

### 4.4 Precedence

`INTERSECT` binds tighter than `UNION` and `EXCEPT`. Use parentheses when
mixing operators to be explicit:

```sql
-- This means: A UNION (B INTERSECT C)
SELECT ... UNION SELECT ... INTERSECT SELECT ...;

-- Use parentheses to override:
(SELECT ... UNION SELECT ...) INTERSECT SELECT ...;
```

### 4.5 ORDER BY and LIMIT with set operations

`ORDER BY` and `LIMIT` apply to the **final** combined result. To limit
individual legs, wrap them in parentheses or a subquery:

```sql
(SELECT name, price FROM products ORDER BY price DESC LIMIT 5)
UNION ALL
(SELECT name, price FROM products ORDER BY price ASC LIMIT 5)
ORDER BY price;
```

---

## 5. Advanced JOINs

### 5.1 FULL OUTER JOIN

Returns all rows from **both** tables, filling `NULL` where there is no match
on either side. Useful for reconciliation and data comparison.

```sql
-- Reconcile: which products have orders, reviews, both, or neither?
SELECT COALESCE(oi.product_id, r.product_id) AS product_id,
       COUNT(DISTINCT oi.order_id) AS order_count,
       COUNT(DISTINCT r.id)        AS review_count
FROM   (SELECT DISTINCT product_id, order_id FROM order_items) oi
FULL   OUTER JOIN reviews r ON r.product_id = oi.product_id
GROUP  BY COALESCE(oi.product_id, r.product_id)
ORDER  BY product_id;
```

### 5.2 Self-joins

Join a table to itself. Common for hierarchical or comparison queries.

```sql
-- Employee and their direct manager
SELECT e.name  AS employee,
       e.title AS employee_title,
       m.name  AS manager,
       m.title AS manager_title
FROM   employees e
LEFT   JOIN employees m ON m.id = e.manager_id
ORDER  BY e.id;
```

```sql
-- Pairs of products in the same category with a price difference > 500
SELECT p1.name AS product_a,
       p2.name AS product_b,
       p1.price - p2.price AS price_diff
FROM   products p1
JOIN   products p2
       ON  p1.category_id = p2.category_id
       AND p1.id < p2.id                      -- avoid duplicates and self-pairs
WHERE  ABS(p1.price - p2.price) > 500;
```

### 5.3 Anti-joins -- finding non-matching rows

An anti-join returns rows from one table that have **no match** in the other.

**Pattern 1: LEFT JOIN ... WHERE NULL** (also called "exclusion join")

```sql
-- Customers who never placed an order
SELECT c.first_name, c.last_name
FROM   customers c
LEFT   JOIN orders o ON o.customer_id = c.id
WHERE  o.id IS NULL;
```

**Pattern 2: NOT EXISTS**

```sql
SELECT c.first_name, c.last_name
FROM   customers c
WHERE  NOT EXISTS (
           SELECT 1 FROM orders o
           WHERE  o.customer_id = c.id
       );
```

**Pattern 3: NOT IN** (use with caution)

```sql
SELECT first_name, last_name
FROM   customers
WHERE  id NOT IN (SELECT customer_id FROM orders);
```

`NOT IN` is **dangerous** when the subquery can return `NULL`: if *any* value
is `NULL`, the entire condition evaluates to `NULL` and no rows are returned.
Always prefer `NOT EXISTS` or the LEFT JOIN pattern when NULLs are possible.

**Performance comparison:**

All three patterns often produce the same execution plan in PostgreSQL.
The planner recognises the anti-join pattern and rewrites them equivalently.
Still, `NOT EXISTS` is the safest and most readable default.

---

## Summary

| Technique | When to use |
|-----------|-------------|
| Scalar subquery | Need a single computed value inline |
| Correlated subquery | Per-row comparison against an aggregate of related rows |
| CTE (`WITH`) | Break a complex query into readable, named steps |
| `MATERIALIZED` / `NOT MATERIALIZED` | Tune CTE performance explicitly |
| `LATERAL` join | Top-N per group, correlated set-returning functions |
| `UNION` / `INTERSECT` / `EXCEPT` | Combine or compare result sets |
| `FULL OUTER JOIN` | Reconciliation: find matches and non-matches on both sides |
| Self-join | Compare rows within the same table |
| Anti-join (`NOT EXISTS`) | Find rows with no related row in another table |

---

## Further reading

* [Chapter 7. Queries](https://www.postgresql.org/docs/18/queries.html) -- top-level overview.
* [7.2. Table Expressions](https://www.postgresql.org/docs/18/queries-table-expressions.html) -- `FROM`, joins, `LATERAL`.
* [7.4. Combining Queries (UNION, INTERSECT, EXCEPT)](https://www.postgresql.org/docs/18/queries-union.html)
* [7.8. WITH Queries (Common Table Expressions)](https://www.postgresql.org/docs/18/queries-with.html)
* [SELECT reference](https://www.postgresql.org/docs/18/sql-select.html) -- full syntax grammar.
