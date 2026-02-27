-- =============================================================
-- Module 04 -- Recursive CTEs: Exercises
-- =============================================================
-- Work against the e-commerce sample database.
-- Write your query below each exercise description.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Basic sequence generation
-- -------------------------------------------------------------
-- Use a recursive CTE to generate the numbers 1 through 20.
-- Return: n.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: Date series
-- -------------------------------------------------------------
-- Generate all dates in January 2024 using a recursive CTE
-- (from 2024-01-01 to 2024-01-31 inclusive).
-- Return: day (as DATE).
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: Full org chart with depth
-- -------------------------------------------------------------
-- Starting from the CEO (manager_id IS NULL), build the full
-- organizational chart.
-- Return: name, title, department, depth.
-- Indent the name using REPEAT('  ', depth) || name as
-- "employee".
-- Order by depth, then name.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 4: Category tree with breadcrumb path
-- -------------------------------------------------------------
-- Build the full category tree starting from root categories
-- (parent_id IS NULL). Construct a breadcrumb path as a TEXT
-- column (e.g., 'Electronics > Laptops').
-- Return: id, name, depth, breadcrumb.
-- Order by breadcrumb (this gives depth-first alphabetical
-- ordering).
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: Walk up the hierarchy (leaf to root)
-- -------------------------------------------------------------
-- Starting from Alex Turner (id = 12), walk UP the management
-- chain all the way to the CEO.
-- Return: name, title, distance (0 for Alex, 1 for his
-- manager, etc.).
-- Order by distance.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: Total team size (subtree count)
-- -------------------------------------------------------------
-- For each employee, calculate how many people report to them
-- directly or indirectly (their total team size, NOT counting
-- themselves).
-- Hint: use the org chart CTE to find all descendants, then
-- group and count.
-- Return: name, title, team_size.
-- Only include employees who manage at least 1 person.
-- Order by team_size DESC, name.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 7: Depth-limited traversal
-- -------------------------------------------------------------
-- Show only the first 3 levels of the org chart (CEO = depth
-- 0, their direct reports = depth 1, and depth 2).
-- Put the depth limit INSIDE the recursive term, not in the
-- outer query.
-- Return: name, title, depth.
-- Order by depth, name.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 8: Path as array + depth-first ordering
-- -------------------------------------------------------------
-- Build the category tree and store the path as an INTEGER
-- ARRAY of category ids (e.g., ARRAY[8, 10, 11] for
-- 'Books > Non-Fiction > Programming').
-- Return: name, id_path, depth.
-- Order by id_path (this produces a natural depth-first sort).
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 9: SEARCH and CYCLE clauses (PostgreSQL 14+)
-- -------------------------------------------------------------
-- Part a) Build the org chart using the SEARCH DEPTH FIRST
--   clause to get a proper depth-first ordering by name.
--   Return: name, title, depth, ordercol.
--   Order by ordercol.
--
-- Part b) Build the category tree with the CYCLE clause
--   to safely detect potential cycles on the id column.
--   Return: name, depth, is_cycle, path.
--   Order by depth, name.
-- -------------------------------------------------------------

-- Part a)



-- Part b)




-- -------------------------------------------------------------
-- Exercise 10: Fibonacci sequence
-- -------------------------------------------------------------
-- Generate the first 15 Fibonacci numbers using a recursive
-- CTE.
-- Return: position (1-based), fibonacci_number.
-- Hint: track three columns: n, a (current), b (next), where
-- each iteration sets a=b and b=a+b.
-- -------------------------------------------------------------


