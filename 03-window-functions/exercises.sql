-- =============================================================
-- Module 03 -- Window Functions: Exercises
-- =============================================================
-- Work against the e-commerce sample database.
-- Write your query below each exercise description.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Basic ranking
-- -------------------------------------------------------------
-- Rank all products by price from most to least expensive.
-- Return: name, price, and three columns:
--   row_num  (ROW_NUMBER)
--   rnk      (RANK)
--   dense_rnk (DENSE_RANK)
-- Order by price descending.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: Ranking within partitions
-- -------------------------------------------------------------
-- Within each category, rank products by price (descending).
-- Return: category name (from the categories table), product
--   name, price, and rank_in_category (use DENSE_RANK).
-- Only show products whose rank_in_category <= 2.
-- Order by category name, rank_in_category.
-- Hint: use a CTE or subquery to filter on the window result.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: LAG -- month-over-month order count
-- -------------------------------------------------------------
-- Calculate the number of orders placed per month (regardless
-- of status) and compare each month to the previous month.
-- Return: month (as TEXT 'YYYY-MM'), order_count,
--   prev_month_count (using LAG), and a column called
--   change (order_count - prev_month_count).
-- Order by month ascending.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 4: LEAD -- next order per customer
-- -------------------------------------------------------------
-- For every non-cancelled order, show when the same customer
-- placed their next order.
-- Return: customer_id, order_id (orders.id), placed_at,
--   total, and next_order_date (using LEAD).
-- Partition by customer_id, order by placed_at.
-- Order the final result by customer_id, placed_at.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: Running total
-- -------------------------------------------------------------
-- Compute a running total of revenue per customer, considering
-- only non-cancelled orders, ordered by placed_at.
-- Return: customer_id, order_id (orders.id), placed_at, total,
--   running_total.
-- Use an explicit frame clause (ROWS BETWEEN UNBOUNDED
-- PRECEDING AND CURRENT ROW).
-- Order by customer_id, placed_at.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: Moving average with frame clause
-- -------------------------------------------------------------
-- Calculate a 3-order moving average of order totals across
-- ALL non-cancelled orders (no partitioning), ordered by
-- placed_at.
-- Return: order_id (orders.id), placed_at, total,
--   moving_avg_3 (rounded to 2 decimals).
-- Use ROWS BETWEEN 2 PRECEDING AND CURRENT ROW.
-- Order by placed_at.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 7: FIRST_VALUE and LAST_VALUE
-- -------------------------------------------------------------
-- For each department, show every employee alongside the name
-- of the highest-paid and lowest-paid employee in that
-- department.
-- Return: department, name, salary, highest_paid, lowest_paid.
-- Remember: you need an explicit frame to make LAST_VALUE
-- work correctly (ROWS BETWEEN UNBOUNDED PRECEDING AND
-- UNBOUNDED FOLLOWING).
-- Order by department, salary DESC.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 8: NTILE -- salary quartiles
-- -------------------------------------------------------------
-- Divide ALL employees into 4 salary quartiles (across the
-- entire company, not per department).
-- Return: name, department, salary, quartile.
-- Order by quartile, salary DESC.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 9: Aggregate window + FILTER
-- -------------------------------------------------------------
-- For each customer, show every order with:
--   - total_orders: the customer's total number of orders
--     (all statuses)
--   - delivered_orders: how many of the customer's orders
--     have status = 'delivered'
-- Use COUNT(*) OVER and COUNT(*) FILTER (WHERE ...) OVER.
-- Return: customer_id, order_id (orders.id), status, total,
--   total_orders, delivered_orders.
-- Order by customer_id, placed_at.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 10: Named window + gaps-and-islands
-- -------------------------------------------------------------
-- Find consecutive "streaks" of days that had at least one
-- order placed. Two orders on the same day count as one day.
-- Steps:
--   1. Get distinct order dates.
--   2. Use ROW_NUMBER to generate a sequence.
--   3. Subtract the row number (cast to int) from the date
--      to create an island identifier.
--   4. Group by island to find streak_start, streak_end,
--      and streak_length.
-- Return: streak_start, streak_end, streak_length.
-- Order by streak_start.
-- Bonus: use a named WINDOW clause in at least one step.
-- -------------------------------------------------------------


