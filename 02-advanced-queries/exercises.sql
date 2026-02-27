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


