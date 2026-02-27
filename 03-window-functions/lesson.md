# Module 03 -- Window Functions

## What is a window function?

A **window function** performs a calculation across a set of rows that are somehow
related to the current row. Unlike `GROUP BY` aggregations, window functions do
**not** collapse rows into a single output row -- every row in the result set
keeps its own identity.

| Feature | `GROUP BY` aggregate | Window function |
|---------|---------------------|-----------------|
| Rows returned | One per group | One per input row |
| Access to individual row data | No (only grouped columns) | Yes |
| Requires `OVER` clause | No | Yes |
| Allowed in `WHERE` / `HAVING` | Yes (via aggregate) | No |

Think of it this way: `GROUP BY` summarises data; a window function **annotates**
each row with a summary value computed from its neighbours.

### Quick comparison

```sql
-- GROUP BY: one row per category
SELECT category_id, AVG(price) AS avg_price
FROM products
GROUP BY category_id;

-- Window function: every product row, plus its category average
SELECT
    name,
    category_id,
    price,
    AVG(price) OVER (PARTITION BY category_id) AS avg_price_in_category
FROM products;
```

In the second query each product row is preserved intact, but a new column
shows the average price computed across all products that share the same
`category_id`.

---

## The OVER clause

Every window function call requires an `OVER` clause. Its general syntax is:

```
function_name(...) OVER (
    [PARTITION BY expr [, ...]]
    [ORDER BY expr [ASC | DESC | USING op] [NULLS {FIRST | LAST}] [, ...]]
    [frame_clause]
)
```

### PARTITION BY

Divides the result set into **partitions** (groups). The function is computed
independently for each partition. Omitting `PARTITION BY` treats the entire
result set as a single partition.

```sql
-- Average salary per department, shown on every employee row
SELECT
    name,
    department,
    salary,
    AVG(salary) OVER (PARTITION BY department) AS dept_avg
FROM employees;
```

### ORDER BY

Within each partition, `ORDER BY` controls the **logical ordering** of rows.
For ranking functions this determines how ranks are assigned. For frame-aware
functions it determines which rows fall inside the frame.

```sql
-- Cumulative order total per customer, ordered by date
SELECT
    customer_id,
    placed_at,
    total,
    SUM(total) OVER (PARTITION BY customer_id ORDER BY placed_at) AS running_total
FROM orders;
```

### Combining PARTITION BY and ORDER BY

You can use both at the same time. The partition determines the boundary; the
ordering determines how rows inside that boundary are processed.

```sql
SELECT
    department,
    name,
    salary,
    RANK() OVER (PARTITION BY department ORDER BY salary DESC) AS dept_rank
FROM employees;
```

---

## Ranking functions

These functions assign a position to each row based on the `ORDER BY` inside the
window. They **do not** accept arguments (except `NTILE`).

| Function | Gaps? | Description |
|----------|-------|-------------|
| `ROW_NUMBER()` | N/A | Unique sequential number, 1..N. Ties are broken arbitrarily. |
| `RANK()` | Yes | Same rank for ties; the next rank skips (1,2,2,4). |
| `DENSE_RANK()` | No | Same rank for ties; the next rank is consecutive (1,2,2,3). |
| `NTILE(n)` | N/A | Distributes rows into *n* roughly equal buckets, numbered 1..*n*. |

Additional ranking-related functions:

| Function | Returns |
|----------|---------|
| `PERCENT_RANK()` | `(rank - 1) / (total_rows - 1)`, ranging from 0 to 1. |
| `CUME_DIST()` | Fraction of rows with a value less than or equal to the current row's value. |

### Example: ranking products by price within their category

```sql
SELECT
    p.name,
    c.name AS category,
    p.price,
    ROW_NUMBER() OVER w AS row_num,
    RANK()       OVER w AS rnk,
    DENSE_RANK() OVER w AS dense_rnk
FROM products p
JOIN categories c ON c.id = p.category_id
WINDOW w AS (PARTITION BY p.category_id ORDER BY p.price DESC);
```

### Example: quartiles with NTILE

```sql
-- Split employees into 4 salary quartiles within each department
SELECT
    name,
    department,
    salary,
    NTILE(4) OVER (PARTITION BY department ORDER BY salary) AS quartile
FROM employees;
```

---

## Value functions (offset and frame functions)

These functions return values from **specific rows** relative to the current row
or the window frame.

### LAG and LEAD

Access a row at a fixed offset before (`LAG`) or after (`LEAD`) the current row,
according to the window's `ORDER BY`.

```
LAG  (value [, offset [, default]])
LEAD (value [, offset [, default]])
```

- `offset` defaults to 1.
- `default` defaults to `NULL` (returned when the offset goes beyond the
  partition boundary).

```sql
-- Month-over-month revenue comparison
WITH monthly AS (
    SELECT
        DATE_TRUNC('month', placed_at) AS month,
        SUM(total) AS revenue
    FROM orders
    WHERE status <> 'cancelled'
    GROUP BY 1
)
SELECT
    month,
    revenue,
    LAG(revenue) OVER (ORDER BY month) AS prev_month,
    ROUND(
        (revenue - LAG(revenue) OVER (ORDER BY month))
        / LAG(revenue) OVER (ORDER BY month) * 100, 2
    ) AS growth_pct
FROM monthly
ORDER BY month;
```

### FIRST_VALUE, LAST_VALUE, NTH_VALUE

These retrieve values from specific positions within the **window frame** (not
just the partition).

```sql
FIRST_VALUE(expr)         -- first row of the frame
LAST_VALUE(expr)          -- last row of the frame
NTH_VALUE(expr, n)        -- n-th row of the frame (1-based); NULL if no such row
```

**Important caveat with LAST_VALUE.** The default frame is
`RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`, which means `LAST_VALUE`
returns the current row's own value -- probably not what you want. Extend the
frame to see the true last value:

```sql
SELECT
    name,
    department,
    salary,
    FIRST_VALUE(name) OVER w AS highest_paid,
    LAST_VALUE(name)  OVER w AS lowest_paid
FROM employees
WINDOW w AS (
    PARTITION BY department
    ORDER BY salary DESC
    ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
);
```

---

## Aggregate functions as window functions

Any ordinary aggregate (`SUM`, `AVG`, `COUNT`, `MIN`, `MAX`, etc.) can be
turned into a window function by appending `OVER(...)`. The aggregate is
computed over the window frame instead of producing a single grouped row.

```sql
SELECT
    o.id,
    o.customer_id,
    o.total,
    -- running total per customer
    SUM(o.total)   OVER (PARTITION BY o.customer_id ORDER BY o.placed_at)  AS running_total,
    -- average order value so far
    AVG(o.total)   OVER (PARTITION BY o.customer_id ORDER BY o.placed_at)  AS running_avg,
    -- order count so far
    COUNT(*)       OVER (PARTITION BY o.customer_id ORDER BY o.placed_at)  AS order_seq
FROM orders o
WHERE o.status <> 'cancelled'
ORDER BY o.customer_id, o.placed_at;
```

You can also use `FILTER` with window aggregates:

```sql
SELECT
    id,
    status,
    total,
    COUNT(*) FILTER (WHERE status = 'delivered')
        OVER (PARTITION BY customer_id) AS delivered_count
FROM orders;
```

---

## Frame clauses

The **frame** defines the exact subset of rows within the partition that the
function considers for each input row. The full syntax is:

```
{ ROWS | RANGE | GROUPS } frame_start [ frame_exclusion ]
{ ROWS | RANGE | GROUPS } BETWEEN frame_start AND frame_end [ frame_exclusion ]
```

### Frame boundaries

| Boundary | Meaning |
|----------|---------|
| `UNBOUNDED PRECEDING` | First row of the partition |
| `n PRECEDING` | *n* rows/range/groups before the current row |
| `CURRENT ROW` | The current row (or its peer group, depending on mode) |
| `n FOLLOWING` | *n* rows/range/groups after the current row |
| `UNBOUNDED FOLLOWING` | Last row of the partition |

### Default frame

When `ORDER BY` is present, the default frame is:

```
RANGE BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
```

When `ORDER BY` is absent, the default frame is:

```
RANGE BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
```

(i.e., the whole partition.)

### ROWS vs RANGE vs GROUPS

| Mode | Unit of measurement | Notes |
|------|---------------------|-------|
| `ROWS` | Physical row count | Most intuitive. `3 PRECEDING` means exactly 3 rows back. |
| `RANGE` | Value distance from `ORDER BY` column | Requires exactly one `ORDER BY` column. For numerics, `n PRECEDING` means value >= current - n. For timestamps, use an `INTERVAL`. |
| `GROUPS` | Peer groups (rows with equal `ORDER BY` values) | `2 PRECEDING` means the current group plus the 2 groups before it. |

### Frame exclusion (optional)

| Clause | Effect |
|--------|--------|
| `EXCLUDE CURRENT ROW` | Remove the current row from the frame |
| `EXCLUDE GROUP` | Remove the current row's peer group |
| `EXCLUDE TIES` | Remove peers of the current row but keep the current row itself |
| `EXCLUDE NO OTHERS` | Default -- exclude nothing |

### Sliding window examples

**3-row moving average of product ratings:**

```sql
SELECT
    product_id,
    created_at,
    rating,
    ROUND(
        AVG(rating) OVER (
            PARTITION BY product_id
            ORDER BY created_at
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ), 2
    ) AS moving_avg_3
FROM reviews
ORDER BY product_id, created_at;
```

**7-day sliding revenue window (using RANGE with an interval):**

```sql
SELECT
    placed_at::date AS order_date,
    total,
    SUM(total) OVER (
        ORDER BY placed_at
        RANGE BETWEEN INTERVAL '7 days' PRECEDING AND CURRENT ROW
    ) AS revenue_7d
FROM orders
WHERE status <> 'cancelled'
ORDER BY placed_at;
```

---

## Named windows -- the WINDOW clause

When several window functions share the same definition, you can define the
window once and refer to it by name. This reduces duplication and makes queries
easier to maintain.

```sql
SELECT
    name,
    department,
    salary,
    ROW_NUMBER() OVER w AS rn,
    RANK()       OVER w AS rnk,
    DENSE_RANK() OVER w AS drnk,
    salary - FIRST_VALUE(salary) OVER w AS diff_from_top
FROM employees
WINDOW w AS (PARTITION BY department ORDER BY salary DESC);
```

A named window can be **extended** inline if you need to add a frame clause:

```sql
SELECT
    name,
    department,
    salary,
    RANK() OVER w AS rnk,
    SUM(salary) OVER (w ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_sum
FROM employees
WINDOW w AS (PARTITION BY department ORDER BY salary DESC);
```

You cannot override `PARTITION BY` or `ORDER BY` when referencing a named window;
you can only add a frame clause.

---

## Practical patterns

### 1. Running totals

```sql
SELECT
    customer_id,
    placed_at,
    total,
    SUM(total) OVER (
        PARTITION BY customer_id
        ORDER BY placed_at
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_total
FROM orders
WHERE status <> 'cancelled'
ORDER BY customer_id, placed_at;
```

### 2. Moving averages

```sql
-- 3-month moving average of monthly revenue
WITH monthly_revenue AS (
    SELECT
        DATE_TRUNC('month', placed_at) AS month,
        SUM(total) AS revenue
    FROM orders
    WHERE status <> 'cancelled'
    GROUP BY 1
)
SELECT
    month,
    revenue,
    ROUND(
        AVG(revenue) OVER (
            ORDER BY month
            ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
        ), 2
    ) AS moving_avg_3m
FROM monthly_revenue
ORDER BY month;
```

### 3. Top-N per group

Use `ROW_NUMBER` in a subquery or CTE, then filter:

```sql
-- Top 2 most expensive orders per customer
WITH ranked AS (
    SELECT
        customer_id,
        id AS order_id,
        total,
        placed_at,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY total DESC
        ) AS rn
    FROM orders
    WHERE status <> 'cancelled'
)
SELECT *
FROM ranked
WHERE rn <= 2
ORDER BY customer_id, rn;
```

### 4. Percentiles and distribution

```sql
-- Salary percentile rank within each department
SELECT
    name,
    department,
    salary,
    ROUND(PERCENT_RANK() OVER (
        PARTITION BY department ORDER BY salary
    )::numeric, 2) AS pct_rank,
    NTILE(4) OVER (
        PARTITION BY department ORDER BY salary
    ) AS quartile
FROM employees;
```

### 5. Gaps-and-islands

Identify consecutive sequences by comparing a row's value with a generated
sequence. When both increase at the same rate, the difference is constant and
forms an "island."

```sql
-- Find stretches of consecutive days with at least one order
WITH daily AS (
    SELECT DISTINCT placed_at::date AS order_date
    FROM orders
),
islands AS (
    SELECT
        order_date,
        order_date - (ROW_NUMBER() OVER (ORDER BY order_date))::int AS island_id
    FROM daily
)
SELECT
    island_id,
    MIN(order_date) AS streak_start,
    MAX(order_date) AS streak_end,
    COUNT(*)        AS streak_length
FROM islands
GROUP BY island_id
ORDER BY streak_start;
```

The trick: when dates are consecutive the expression `order_date - row_number()`
yields the same value for every row in the sequence, giving us a natural group
identifier.

### 6. Comparing to group extremes

```sql
-- How does each employee's salary compare to the department max and min?
SELECT
    name,
    department,
    salary,
    salary - FIRST_VALUE(salary) OVER w AS diff_from_max,
    salary - LAST_VALUE(salary)  OVER w AS diff_from_min
FROM employees
WINDOW w AS (
    PARTITION BY department
    ORDER BY salary DESC
    ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
);
```

---

## Where window functions can appear

Window functions are allowed **only** in:

- The `SELECT` list
- The `ORDER BY` clause of the query

They are **not** allowed in `WHERE`, `GROUP BY`, or `HAVING` because window
functions execute logically **after** those clauses. If you need to filter on a
window function's result, wrap it in a subquery or CTE:

```sql
-- This will NOT work:
-- SELECT * FROM orders WHERE ROW_NUMBER() OVER (...) <= 3;

-- Instead, use a CTE:
WITH ranked AS (
    SELECT *, ROW_NUMBER() OVER (ORDER BY total DESC) AS rn
    FROM orders
)
SELECT * FROM ranked WHERE rn <= 3;
```

---

## Performance tips

1. **Add indexes on `ORDER BY` columns** used inside `OVER`. The database needs
   sorted data to compute frames efficiently.
2. **Use `ROWS` instead of `RANGE`** when you do not need peer-group semantics.
   `ROWS` can be evaluated without comparing values.
3. **Named windows** do not change performance, but they make maintenance
   easier and reduce the chance of inconsistencies.
4. **Avoid `UNBOUNDED FOLLOWING`** unless you truly need it. A frame ending at
   `CURRENT ROW` can be computed incrementally; one extending to the partition
   end may need to buffer the entire partition.

---

## Further reading

- [PostgreSQL 18 -- Tutorial: Window Functions](https://www.postgresql.org/docs/18/tutorial-window.html)
- [PostgreSQL 18 -- Window Functions reference](https://www.postgresql.org/docs/18/functions-window.html)
- [PostgreSQL 18 -- Window Function Call Syntax](https://www.postgresql.org/docs/18/sql-expressions.html#SYNTAX-WINDOW-FUNCTIONS)
- [PostgreSQL 18 -- Aggregate Functions](https://www.postgresql.org/docs/18/functions-aggregate.html) (any aggregate can be used as a window function)
