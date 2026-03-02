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



-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1:
WITH RECURSIVE nums AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM nums WHERE n < 20
)
SELECT n FROM nums;


-- Exercise 2:
WITH RECURSIVE jan_dates AS (
    SELECT DATE '2024-01-01' AS day
    UNION ALL
    SELECT day + 1 FROM jan_dates WHERE day < DATE '2024-01-31'
)
SELECT day FROM jan_dates;


-- Exercise 3:
WITH RECURSIVE org_chart AS (
    SELECT
        id,
        name,
        title,
        department,
        manager_id,
        0 AS depth
    FROM employees
    WHERE manager_id IS NULL

    UNION ALL

    SELECT
        e.id,
        e.name,
        e.title,
        e.department,
        e.manager_id,
        oc.depth + 1
    FROM employees e
    JOIN org_chart oc ON oc.id = e.manager_id
)
SELECT
    REPEAT('  ', depth) || name AS employee,
    title,
    department,
    depth
FROM org_chart
ORDER BY depth, name;


-- Exercise 4:
WITH RECURSIVE cat_tree AS (
    SELECT
        id,
        name,
        0 AS depth,
        name::TEXT AS breadcrumb
    FROM categories
    WHERE parent_id IS NULL

    UNION ALL

    SELECT
        c.id,
        c.name,
        ct.depth + 1,
        ct.breadcrumb || ' > ' || c.name
    FROM categories c
    JOIN cat_tree ct ON ct.id = c.parent_id
)
SELECT id, name, depth, breadcrumb
FROM cat_tree
ORDER BY breadcrumb;


-- Exercise 5:
WITH RECURSIVE chain AS (
    SELECT id, name, title, manager_id, 0 AS distance
    FROM employees
    WHERE id = 12

    UNION ALL

    SELECT e.id, e.name, e.title, e.manager_id, ch.distance + 1
    FROM employees e
    JOIN chain ch ON ch.manager_id = e.id
)
SELECT name, title, distance
FROM chain
ORDER BY distance;


-- Exercise 6:
WITH RECURSIVE org_chart AS (
    SELECT
        id,
        name,
        title,
        manager_id
    FROM employees
    WHERE manager_id IS NULL

    UNION ALL

    SELECT
        e.id,
        e.name,
        e.title,
        e.manager_id
    FROM employees e
    JOIN org_chart oc ON oc.id = e.manager_id
)
SELECT
    m.name,
    m.title,
    COUNT(*) AS team_size
FROM org_chart oc
JOIN employees m ON m.id = oc.manager_id
GROUP BY m.id, m.name, m.title
ORDER BY team_size DESC, m.name;


-- Exercise 7:
WITH RECURSIVE org_chart AS (
    SELECT id, name, title, manager_id, 0 AS depth
    FROM employees
    WHERE manager_id IS NULL

    UNION ALL

    SELECT e.id, e.name, e.title, e.manager_id, oc.depth + 1
    FROM employees e
    JOIN org_chart oc ON oc.id = e.manager_id
    WHERE oc.depth < 2
)
SELECT name, title, depth
FROM org_chart
ORDER BY depth, name;


-- Exercise 8:
WITH RECURSIVE cat_tree AS (
    SELECT
        id,
        name,
        0 AS depth,
        ARRAY[id] AS id_path
    FROM categories
    WHERE parent_id IS NULL

    UNION ALL

    SELECT
        c.id,
        c.name,
        ct.depth + 1,
        ct.id_path || c.id
    FROM categories c
    JOIN cat_tree ct ON ct.id = c.parent_id
)
SELECT name, id_path, depth
FROM cat_tree
ORDER BY id_path;


-- Exercise 9:
-- Part a)
WITH RECURSIVE org_chart AS (
    SELECT id, name, title, manager_id, 0 AS depth
    FROM employees
    WHERE manager_id IS NULL

    UNION ALL

    SELECT e.id, e.name, e.title, e.manager_id, oc.depth + 1
    FROM employees e
    JOIN org_chart oc ON oc.id = e.manager_id
) SEARCH DEPTH FIRST BY name SET ordercol
SELECT name, title, depth, ordercol
FROM org_chart
ORDER BY ordercol;

-- Part b)
WITH RECURSIVE cat_tree AS (
    SELECT id, name, parent_id, 0 AS depth
    FROM categories
    WHERE parent_id IS NULL

    UNION ALL

    SELECT c.id, c.name, c.parent_id, ct.depth + 1
    FROM categories c
    JOIN cat_tree ct ON ct.id = c.parent_id
) CYCLE id SET is_cycle USING path
SELECT name, depth, is_cycle, path
FROM cat_tree
ORDER BY depth, name;


-- Exercise 10:
WITH RECURSIVE fib AS (
    SELECT 1 AS n, 0::BIGINT AS a, 1::BIGINT AS b

    UNION ALL

    SELECT n + 1, b, a + b
    FROM fib
    WHERE n < 15
)
SELECT n AS position, a AS fibonacci_number
FROM fib;

*/
