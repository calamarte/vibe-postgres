-- =============================================================
-- Module 02 -- Advanced Queries: Exercises
-- =============================================================
-- Work against the e-commerce sample database.
-- Write your query below each exercise description.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Scalar subquery
-- -------------------------------------------------------------
-- Find all products whose price is strictly above the overall
-- average product price.
-- Return: name, price, and the overall average (rounded to 2
-- decimal places) as a column called avg_price.
-- Order by price descending.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: Correlated subquery
-- -------------------------------------------------------------
-- Find products whose price is above the average price within
-- their own category.
-- Return: product name, category_id, price, and the category
-- average (rounded to 2 decimals) as cat_avg_price.
-- Order by category_id, then price descending.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: Anti-join -- customers who never ordered
-- -------------------------------------------------------------
-- Find customers who have never placed any order.
-- Write TWO versions:
--   a) Using LEFT JOIN ... WHERE NULL
--   b) Using NOT EXISTS
-- Return: first_name, last_name, email.
-- Order by last_name.
-- -------------------------------------------------------------

-- Version a)


-- Version b)



-- -------------------------------------------------------------
-- Exercise 4: EXISTS -- customers with both orders and reviews
-- -------------------------------------------------------------
-- Find customers who have placed at least one order AND have
-- written at least one review.
-- Use EXISTS for both conditions (not IN, not JOIN).
-- Return: first_name, last_name.
-- Order by last_name.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: CTE report -- monthly revenue with growth
-- -------------------------------------------------------------
-- Build a month-over-month revenue report using CTEs.
-- Step 1 (CTE): Calculate total revenue per month from non-
--   cancelled orders.
-- Step 2 (CTE or final SELECT): Add previous month revenue
--   and compute growth percentage.
-- Return: month (as 'YYYY-MM'), revenue, prev_month_revenue,
--   growth_pct (rounded to 1 decimal, NULL for the first month).
-- Order by month ascending.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: LATERAL -- top 2 most expensive products per category
-- -------------------------------------------------------------
-- For every category that has products, show the top 2 most
-- expensive products.
-- Use LATERAL (not window functions).
-- Return: category name, product name, price.
-- Order by category name, then price descending.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 7: Set operations
-- -------------------------------------------------------------
-- a) Find product IDs that have been ordered but never reviewed.
--    Use EXCEPT.
--
-- b) Find customer IDs who have both placed an order AND written
--    a review. Use INTERSECT.
--
-- Return results ordered by id ascending in both cases.
-- -------------------------------------------------------------

-- Part a)


-- Part b)



-- -------------------------------------------------------------
-- Exercise 8: Self-join -- employee pairs in the same department
-- -------------------------------------------------------------
-- List all pairs of employees who work in the same department
-- and have a salary difference of more than $30,000.
-- Avoid duplicate pairs (only show each pair once, where
-- the higher-paid employee comes first).
-- Return: higher_paid (name), lower_paid (name), department,
--   salary_diff.
-- Order by salary_diff descending.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 9: CTE with MATERIALIZED -- product rating summary
-- -------------------------------------------------------------
-- Write a query that:
--   1. Uses a MATERIALIZED CTE to compute each product's
--      average rating and review count.
--   2. Joins that CTE to the products table TWICE: once to get
--      the product's own stats, and once to find all products
--      in the same category that have a higher average rating.
-- Return: product name, avg_rating (rounded to 1 decimal),
--   review_count, and a count of same-category products with
--   a higher rating called products_ranked_above.
-- Only include products that have at least one review.
-- Order by avg_rating descending, product name.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 10: LATERAL + anti-join -- categories with no sales
-- -------------------------------------------------------------
-- Find categories that have products but where none of those
-- products have ever appeared in any order.
-- Use a LATERAL subquery to check for order_items, combined
-- with an anti-join pattern.
-- Return: category name.
-- Order by category name.
-- -------------------------------------------------------------



-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1:
SELECT
    p.name,
    p.price,
    ROUND((SELECT AVG(price) FROM products), 2) AS avg_price
FROM products p
WHERE p.price > (SELECT AVG(price) FROM products)
ORDER BY p.price DESC;


-- Exercise 2:
SELECT
    p.name,
    p.category_id,
    p.price,
    ROUND(
        (SELECT AVG(p2.price)
         FROM products p2
         WHERE p2.category_id = p.category_id),
        2
    ) AS cat_avg_price
FROM products p
WHERE p.price > (
    SELECT AVG(p2.price)
    FROM products p2
    WHERE p2.category_id = p.category_id
)
ORDER BY p.category_id, p.price DESC;


-- Exercise 3:
-- Version a)
SELECT c.first_name, c.last_name, c.email
FROM customers c
LEFT JOIN orders o ON o.customer_id = c.id
WHERE o.id IS NULL
ORDER BY c.last_name;

-- Version b)
SELECT c.first_name, c.last_name, c.email
FROM customers c
WHERE NOT EXISTS (
    SELECT 1 FROM orders o WHERE o.customer_id = c.id
)
ORDER BY c.last_name;


-- Exercise 4:
SELECT c.first_name, c.last_name
FROM customers c
WHERE EXISTS (
    SELECT 1 FROM orders o WHERE o.customer_id = c.id
)
AND EXISTS (
    SELECT 1 FROM reviews r WHERE r.customer_id = c.id
)
ORDER BY c.last_name;


-- Exercise 5:
WITH monthly_revenue AS (
    SELECT
        TO_CHAR(placed_at, 'YYYY-MM') AS month,
        SUM(total) AS revenue
    FROM orders
    WHERE status <> 'cancelled'
    GROUP BY TO_CHAR(placed_at, 'YYYY-MM')
),
with_prev AS (
    SELECT
        month,
        revenue,
        LAG(revenue) OVER (ORDER BY month) AS prev_month_revenue
    FROM monthly_revenue
)
SELECT
    month,
    revenue,
    prev_month_revenue,
    ROUND(
        ((revenue - prev_month_revenue) / prev_month_revenue * 100)::NUMERIC,
        1
    ) AS growth_pct
FROM with_prev
ORDER BY month;


-- Exercise 6:
SELECT
    c.name  AS category_name,
    lp.name AS product_name,
    lp.price
FROM categories c
JOIN LATERAL (
    SELECT p.name, p.price
    FROM products p
    WHERE p.category_id = c.id
    ORDER BY p.price DESC
    LIMIT 2
) lp ON TRUE
ORDER BY c.name, lp.price DESC;


-- Exercise 7:
-- Part a)
SELECT product_id
FROM order_items
EXCEPT
SELECT product_id
FROM reviews
ORDER BY product_id;

-- Part b)
SELECT customer_id
FROM orders
INTERSECT
SELECT customer_id
FROM reviews
ORDER BY customer_id;


-- Exercise 8:
SELECT
    e1.name       AS higher_paid,
    e2.name       AS lower_paid,
    e1.department,
    e1.salary - e2.salary AS salary_diff
FROM employees e1
JOIN employees e2
    ON e1.department = e2.department
   AND e1.salary > e2.salary
WHERE (e1.salary - e2.salary) > 30000
ORDER BY salary_diff DESC;


-- Exercise 9:
WITH MATERIALIZED product_stats AS (
    SELECT
        product_id,
        ROUND(AVG(rating)::NUMERIC, 1) AS avg_rating,
        COUNT(*) AS review_count
    FROM reviews
    GROUP BY product_id
)
SELECT
    p.name,
    ps.avg_rating,
    ps.review_count,
    COUNT(ps2.product_id) AS products_ranked_above
FROM products p
JOIN product_stats ps ON ps.product_id = p.id
LEFT JOIN product_stats ps2
    ON ps2.product_id <> p.id
   AND ps2.avg_rating > ps.avg_rating
   AND EXISTS (
       SELECT 1 FROM products p2
       WHERE p2.id = ps2.product_id
         AND p2.category_id = p.category_id
   )
GROUP BY p.name, ps.avg_rating, ps.review_count
ORDER BY ps.avg_rating DESC, p.name;


-- Exercise 10:
SELECT c.name AS category_name
FROM categories c
WHERE EXISTS (
    SELECT 1 FROM products p WHERE p.category_id = c.id
)
AND NOT EXISTS (
    SELECT 1
    FROM products p
    JOIN LATERAL (
        SELECT 1
        FROM order_items oi
        WHERE oi.product_id = p.id
        LIMIT 1
    ) sold ON TRUE
    WHERE p.category_id = c.id
)
ORDER BY c.name;

*/
