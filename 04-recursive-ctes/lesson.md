# Module 04 -- Recursive CTEs

## Introduction

A regular CTE (`WITH ...`) gives you a named subquery you can reference once or many
times in the same statement. A **recursive CTE** (`WITH RECURSIVE ...`) goes further:
it lets a query reference *its own output*, enabling iterative computation that plain
SQL cannot express -- tree traversal, graph walks, series generation, and more.

PostgreSQL evaluates recursive CTEs iteratively under the hood, even though the syntax
looks declarative. Understanding the internal work-table algorithm is the key to
writing correct and efficient recursive queries.

> **Reference:** <https://www.postgresql.org/docs/18/queries-with.html#QUERIES-WITH-RECURSIVE>

---

## 1. WITH RECURSIVE Syntax

Every recursive CTE has exactly two parts joined by `UNION` or `UNION ALL`:

```sql
WITH RECURSIVE cte_name (col1, col2, ...) AS (
    -- Base case (non-recursive term)
    SELECT ...
  UNION ALL                        -- or UNION
    -- Recursive term (references cte_name)
    SELECT ...
    FROM cte_name
    JOIN ...
    WHERE <termination condition>
)
SELECT * FROM cte_name;
```

**Rules:**

- Only the *recursive term* (the part after `UNION [ALL]`) may reference the CTE
  itself.
- The recursive term must eventually produce zero rows; otherwise the query loops
  forever.
- You can combine `SEARCH` and `CYCLE` clauses (PostgreSQL 14+) after the closing
  parenthesis to control traversal order and detect cycles.

---

## 2. How Recursion Works Step by Step -- The Work Table

PostgreSQL does not use actual recursion internally. It uses an iterative algorithm
with a **working table**:

```
1.  Evaluate the NON-RECURSIVE term.
    -> Place the result rows into a "working table" (WT).
    -> Copy the same rows into the overall result set.

2.  WHILE the working table is not empty:
      a. Evaluate the RECURSIVE term, replacing every reference to the
         CTE with the current contents of the working table.
      b. Collect the output into an "intermediate table" (IT).
      c. (If UNION: remove duplicates and rows already in the result set.)
      d. Append the intermediate table rows to the result set.
      e. Replace the working table with the intermediate table.
      f. Empty the intermediate table.

3.  Return the accumulated result set.
```

### Walkthrough: Sum of 1 to 5

```sql
WITH RECURSIVE counter(n) AS (
    SELECT 1                    -- base case
  UNION ALL
    SELECT n + 1                -- recursive term
    FROM counter
    WHERE n < 5                 -- termination condition
)
SELECT * FROM counter;
```

| Iteration | Working table (WT) | Recursive term produces | Result set after iteration |
|-----------|--------------------|-------------------------|----------------------------|
| 0 (base)  | {1}                | --                      | {1}                        |
| 1         | {1}                | {2}                     | {1, 2}                     |
| 2         | {2}                | {3}                     | {1, 2, 3}                  |
| 3         | {3}                | {4}                     | {1, 2, 3, 4}               |
| 4         | {4}                | {5}                     | {1, 2, 3, 4, 5}            |
| 5         | {5}                | {} (n=5, WHERE fails)   | {1, 2, 3, 4, 5}            |

The working table becomes empty, so the loop stops.

---

## 3. UNION vs UNION ALL

| Aspect           | `UNION ALL`                         | `UNION`                                  |
|------------------|-------------------------------------|------------------------------------------|
| Duplicates       | Keeps every row                     | Discards rows already in the result set  |
| Performance      | Faster (no de-dup check per round)  | Slower (hash/sort check every iteration) |
| Cycle safety     | Does NOT prevent infinite loops     | Provides *partial* cycle protection      |
| Typical use      | Trees (no cycles by definition)     | Graphs (may have cycles)                 |

**Important:** `UNION` de-duplicates on *entire rows*, so it only prevents cycles when
the recursive term produces the exact same row values it saw before. If the query adds
changing columns (like `depth`), those values differ each iteration and `UNION` will
*not* stop the cycle. Always use explicit cycle detection for graphs.

### Example -- UNION stopping a cycle

```sql
-- Imagine a small directed graph: A -> B -> C -> A (cycle)
CREATE TEMP TABLE edges(src TEXT, dst TEXT);
INSERT INTO edges VALUES ('A','B'), ('B','C'), ('C','A');

-- UNION silently drops (A,B,C,A) because (A),(B),(C) already exist
WITH RECURSIVE reachable(node) AS (
    SELECT 'A'::TEXT
  UNION                           -- not UNION ALL!
    SELECT e.dst
    FROM reachable r
    JOIN edges e ON e.src = r.node
)
SELECT * FROM reachable;
-- Returns: A, B, C  (terminates correctly)
```

Switch to `UNION ALL` here and the query runs forever.

---

## 4. Tree Traversal: Organizational Hierarchy

Our `employees` table is a classic adjacency-list tree: every row points to its parent
via `manager_id`, and the CEO has `manager_id IS NULL`.

### Full org chart with depth

```sql
WITH RECURSIVE org_chart AS (
    -- Base case: the CEO (no manager)
    SELECT
        id,
        name,
        title,
        manager_id,
        0 AS depth
    FROM employees
    WHERE manager_id IS NULL

  UNION ALL

    -- Recursive term: employees whose manager is already in the result
    SELECT
        e.id,
        e.name,
        e.title,
        e.manager_id,
        oc.depth + 1
    FROM employees e
    JOIN org_chart oc ON e.manager_id = oc.id
)
SELECT
    REPEAT('  ', depth) || name AS employee,
    title,
    depth
FROM org_chart
ORDER BY depth, name;
```

Iteration walkthrough with our seed data:

| Iteration | Working table contains     | Adds to result                              |
|-----------|----------------------------|---------------------------------------------|
| 0 (base)  | Sarah Chen (CEO)           | Sarah Chen, depth 0                         |
| 1         | Sarah Chen                 | Mike Rodriguez, Lisa Park (depth 1)         |
| 2         | Mike, Lisa                 | James Wilson, Anna Kowalski, Tom Harris (2)  |
| 3         | James, Anna, Tom           | Emily Zhang, Ryan O'Brien, Mia Johnson, ... |
| 4         | Emily, Ryan, Mia, Noah,... | Sofia Martinez, Chris Lee, Diana Patel, ... |
| 5         | Sofia, Chris, Diana,...    | Alex Turner (depth 5)                       |
| 6         | Alex Turner                | {} -- no employees report to Alex           |

### Category tree

The `categories` table uses the same adjacency-list pattern with `parent_id`:

```sql
WITH RECURSIVE cat_tree AS (
    SELECT id, name, parent_id, 0 AS depth
    FROM categories
    WHERE parent_id IS NULL

  UNION ALL

    SELECT c.id, c.name, c.parent_id, ct.depth + 1
    FROM categories c
    JOIN cat_tree ct ON c.parent_id = ct.id
)
SELECT
    REPEAT('  ', depth) || name AS category,
    depth
FROM cat_tree
ORDER BY depth, name;
```

---

## 5. Building Paths: The Materialized Path Pattern

Instead of just tracking depth, you can accumulate the full path from root to leaf.
This is useful for breadcrumbs, file-system-like displays, or sorting in tree order.

### Text path (breadcrumb)

```sql
WITH RECURSIVE cat_path AS (
    SELECT
        id,
        name,
        parent_id,
        name AS full_path          -- root starts with just its own name
    FROM categories
    WHERE parent_id IS NULL

  UNION ALL

    SELECT
        c.id,
        c.name,
        c.parent_id,
        cp.full_path || ' > ' || c.name   -- append child name
    FROM categories c
    JOIN cat_path cp ON c.parent_id = cp.id
)
SELECT full_path
FROM cat_path
ORDER BY full_path;
```

Result (excerpt):

```
 Books
 Books > Fiction
 Books > Non-Fiction
 Books > Non-Fiction > Programming
 Clothing
 Clothing > Men
 Clothing > Women
 Electronics
 Electronics > Accessories
 Electronics > Laptops
 Electronics > Smartphones
 Home & Garden
 Home & Garden > Furniture
 Home & Garden > Kitchen
```

### Array path (for programmatic use and depth-first ordering)

```sql
WITH RECURSIVE cat_path AS (
    SELECT
        id,
        name,
        ARRAY[id] AS id_path,
        ARRAY[name] AS name_path
    FROM categories
    WHERE parent_id IS NULL

  UNION ALL

    SELECT
        c.id,
        c.name,
        cp.id_path  || c.id,
        cp.name_path || c.name
    FROM categories c
    JOIN cat_path cp ON c.parent_id = cp.id
)
SELECT
    id,
    name,
    id_path,
    array_to_string(name_path, ' > ') AS breadcrumb
FROM cat_path
ORDER BY id_path;   -- depth-first order!
```

Ordering by the array column gives you a natural depth-first sort because
PostgreSQL compares arrays element by element.

---

## 6. Depth Tracking and Limiting Recursion

Always add a `depth` counter. It serves two purposes:

1. **Display** -- indent or label each level.
2. **Safety net** -- limit how deep recursion can go to protect against runaway
   queries or unexpectedly deep hierarchies.

```sql
WITH RECURSIVE org AS (
    SELECT id, name, manager_id, 0 AS depth
    FROM employees
    WHERE manager_id IS NULL

  UNION ALL

    SELECT e.id, e.name, e.manager_id, o.depth + 1
    FROM employees e
    JOIN org o ON e.manager_id = o.id
    WHERE o.depth < 10              -- hard safety limit
)
SELECT * FROM org;
```

If the data accidentally contains a cycle (e.g., somebody's manager_id points back
up the tree), the `depth < 10` guard prevents the query from spinning forever.

You can also use `LIMIT` in the outer query while developing:

```sql
WITH RECURSIVE deep AS (
    SELECT 1 AS n
  UNION ALL
    SELECT n + 1 FROM deep   -- no termination!
)
SELECT n FROM deep LIMIT 20;   -- stops after 20 rows
```

This is fine for debugging, but never rely on `LIMIT` as the only safety mechanism
in production. PostgreSQL will still materialize all rows in some plans before
applying `LIMIT`.

---

## 7. Graph Traversal Patterns

Trees are a special case of directed graphs. Real-world data can have more complex
structures -- a node may be reachable through multiple paths, or cycles may exist.

### Reachability: all nodes reachable from a starting point

```sql
-- Example: find all employees in the org reachable under CTO (id=2)
WITH RECURSIVE reachable AS (
    SELECT id, name, manager_id
    FROM employees
    WHERE id = 2                -- start node

  UNION ALL

    SELECT e.id, e.name, e.manager_id
    FROM employees e
    JOIN reachable r ON e.manager_id = r.id
)
SELECT * FROM reachable;
```

Because `employees` is a tree (no cycles), `UNION ALL` is safe here. For a graph
with cycles, you need cycle detection.

### Walking up: from leaf to root

Recursive CTEs can walk *up* a hierarchy too. Instead of finding children, find
ancestors:

```sql
-- Management chain from Alex Turner (id=12) to the CEO
WITH RECURSIVE chain AS (
    SELECT id, name, title, manager_id, 0 AS distance
    FROM employees
    WHERE id = 12               -- start at the leaf

  UNION ALL

    SELECT e.id, e.name, e.title, e.manager_id, c.distance + 1
    FROM employees e
    JOIN chain c ON e.id = c.manager_id   -- walk to the parent
)
SELECT name, title, distance
FROM chain
ORDER BY distance;
```

Result:

```
 name            | title                    | distance
-----------------+--------------------------+----------
 Alex Turner     | Junior Engineer          |        0
 Sofia Martinez  | Backend Engineer         |        1
 Emily Zhang     | Senior Backend Engineer  |        2
 James Wilson    | VP Engineering           |        3
 Mike Rodriguez  | CTO                      |        4
 Sarah Chen      | CEO                      |        5
```

---

## 8. Cycle Detection

### 8a. Manual cycle detection (works on all PostgreSQL versions)

Track visited nodes in an array. Before adding a new row, check whether the node
is already in the path:

```sql
WITH RECURSIVE search_graph(id, name, parent_id, depth, is_cycle, path) AS (
    SELECT
        c.id, c.name, c.parent_id,
        0,
        FALSE,
        ARRAY[c.id]
    FROM categories c
    WHERE parent_id IS NULL

  UNION ALL

    SELECT
        c.id, c.name, c.parent_id,
        sg.depth + 1,
        c.id = ANY(sg.path),              -- cycle detected?
        sg.path || c.id
    FROM categories c
    JOIN search_graph sg ON c.parent_id = sg.id
    WHERE NOT sg.is_cycle                  -- stop if cycle found
)
SELECT * FROM search_graph;
```

The `is_cycle` column will be `TRUE` for any row that would revisit a node already
in `path`. The `WHERE NOT sg.is_cycle` in the recursive term stops expansion along
that branch.

### 8b. The CYCLE clause (PostgreSQL 14+)

PostgreSQL 14 introduced the `CYCLE` clause, which does the same thing with cleaner
syntax:

```sql
WITH RECURSIVE cat_tree AS (
    SELECT id, name, parent_id, 0 AS depth
    FROM categories
    WHERE parent_id IS NULL

  UNION ALL

    SELECT c.id, c.name, c.parent_id, ct.depth + 1
    FROM categories c
    JOIN cat_tree ct ON c.parent_id = ct.id
) CYCLE id SET is_cycle USING path
SELECT id, name, depth, is_cycle
FROM cat_tree;
```

How it works:

- `CYCLE id` -- the column(s) to monitor for repeated values.
- `SET is_cycle` -- adds a boolean column that becomes `TRUE` when a cycle is found.
- `USING path` -- adds an array column that records the traversal path.
- Expansion automatically stops on branches where `is_cycle` is `TRUE`.

### The SEARCH clause (PostgreSQL 14+)

Closely related to `CYCLE`, the `SEARCH` clause controls traversal order:

```sql
WITH RECURSIVE org AS (
    SELECT id, name, manager_id
    FROM employees
    WHERE manager_id IS NULL

  UNION ALL

    SELECT e.id, e.name, e.manager_id
    FROM employees e
    JOIN org o ON e.manager_id = o.id
) SEARCH DEPTH FIRST BY name SET ordercol
SELECT * FROM org ORDER BY ordercol;
```

- `SEARCH DEPTH FIRST BY name` -- produces a depth-first ordering sorted by `name`
  within each level.
- `SEARCH BREADTH FIRST BY name` -- produces a breadth-first (level-by-level)
  ordering.
- `SET ordercol` -- the synthetic column you order by.

You can combine `SEARCH` and `CYCLE` on the same CTE:

```sql
WITH RECURSIVE tree AS (
    ...
) SEARCH DEPTH FIRST BY id SET ordercol
  CYCLE id SET is_cycle USING path
SELECT * FROM tree WHERE NOT is_cycle ORDER BY ordercol;
```

---

## 9. Generating Series and Sequences with Recursion

PostgreSQL has the built-in `generate_series()` function, but understanding how to
produce sequences with recursive CTEs is valuable for situations where
`generate_series` does not apply (custom step logic, conditional generation, etc.).

### Date series

```sql
WITH RECURSIVE dates(d) AS (
    SELECT DATE '2024-01-01'                -- start date

  UNION ALL

    SELECT d + INTERVAL '1 day'             -- next day
    FROM dates
    WHERE d < DATE '2024-01-10'             -- end date (exclusive)
)
SELECT d::DATE AS day FROM dates;
```

### Fibonacci sequence

```sql
WITH RECURSIVE fib(n, a, b) AS (
    SELECT 1, 0::BIGINT, 1::BIGINT          -- base: fib(1)=0, fib(2)=1

  UNION ALL

    SELECT n + 1, b, a + b
    FROM fib
    WHERE n < 20
)
SELECT n, a AS fibonacci
FROM fib;
```

### Expanding comma-separated values

Recursive CTEs can also split strings iteratively (though `string_to_table` or
`regexp_split_to_table` are usually better):

```sql
WITH RECURSIVE parts(val, remainder) AS (
    SELECT
        SPLIT_PART('apple,banana,cherry', ',', 1),
        SUBSTRING('apple,banana,cherry' FROM POSITION(',' IN 'apple,banana,cherry') + 1)

  UNION ALL

    SELECT
        SPLIT_PART(remainder, ',', 1),
        CASE
            WHEN POSITION(',' IN remainder) > 0
            THEN SUBSTRING(remainder FROM POSITION(',' IN remainder) + 1)
            ELSE ''
        END
    FROM parts
    WHERE remainder <> ''
)
SELECT val FROM parts;
```

---

## 10. Performance Considerations and Pitfalls

### Materialization

Recursive CTEs in PostgreSQL are always **materialized** -- the result is computed
fully and stored in memory (or spilled to disk) before the outer query runs. You
cannot push predicates from the outer query into the CTE. This means:

```sql
-- The CTE computes the ENTIRE org chart, even though we only want depth <= 2
WITH RECURSIVE org AS ( ... )
SELECT * FROM org WHERE depth <= 2;
```

Put the filter *inside* the recursive term instead:

```sql
WITH RECURSIVE org AS (
    SELECT id, name, manager_id, 0 AS depth
    FROM employees WHERE manager_id IS NULL
  UNION ALL
    SELECT e.id, e.name, e.manager_id, o.depth + 1
    FROM employees e
    JOIN org o ON e.manager_id = o.id
    WHERE o.depth < 2              -- filter HERE
)
SELECT * FROM org;
```

### Indexes matter

The recursive term runs once per iteration. Each iteration performs a join between the
working table and the base table. Make sure the join column on the base table is
indexed:

```sql
-- employees.manager_id should be indexed
CREATE INDEX idx_employees_manager ON employees(manager_id);

-- categories.parent_id should be indexed
CREATE INDEX idx_categories_parent ON categories(parent_id);
```

### Common pitfalls

| Pitfall                          | Consequence                    | Fix                                            |
|----------------------------------|--------------------------------|-------------------------------------------------|
| No termination condition         | Infinite loop, query hangs     | Add `WHERE` clause or use `CYCLE`               |
| Using `UNION ALL` with cycles    | Infinite loop                  | Use `CYCLE` clause or manual path tracking      |
| Filtering in outer query only    | CTE materializes everything    | Move filter into the recursive term             |
| Missing index on join column     | Slow joins every iteration     | Index the parent/foreign key column             |
| Very deep recursion (>1000)      | High memory, slow execution    | Consider materialized path or nested set model  |
| Accumulating large arrays        | Path arrays grow per iteration | Limit depth; consider `UNION` for de-dup        |

### Alternative data models for hierarchies

When recursive CTE performance becomes a bottleneck on large trees (hundreds of
thousands of nodes or very deep nesting), consider:

- **Materialized path** -- store the full path as a text column (`/1/4/7/12/`) and
  query with `LIKE` or `ltree`.
- **Nested sets** -- store `lft` and `rgt` boundaries; fast reads, slow writes.
- **Closure table** -- store every ancestor-descendant pair; fast reads, moderate
  write cost.
- **ltree extension** -- PostgreSQL's built-in extension for hierarchical labels with
  specialized operators and GiST indexes.

---

## Summary

| Concept                | Key idea                                                        |
|------------------------|-----------------------------------------------------------------|
| Base case              | The non-recursive `SELECT` that seeds the working table         |
| Recursive term         | The `SELECT` that references the CTE and expands the result     |
| Working table          | PostgreSQL's internal buffer; replaced each iteration           |
| `UNION ALL`            | Keep all rows; fast but no built-in cycle protection            |
| `UNION`                | De-duplicate; partial cycle protection (fragile)                |
| `CYCLE ... USING path` | Declarative cycle detection (PG14+)                             |
| `SEARCH ... SET col`   | Declarative depth-first / breadth-first ordering (PG14+)        |
| Depth tracking         | `0` in base case, `depth + 1` in recursive term                |
| Path building          | Concatenate arrays or strings to record traversal path          |
| Termination            | `WHERE` in recursive term, `CYCLE`, or depth limit              |

---

## Further Reading

- [PostgreSQL 18 - WITH Queries (Common Table Expressions)](https://www.postgresql.org/docs/18/queries-with.html#QUERIES-WITH-RECURSIVE)
- [PostgreSQL 18 - The ltree Extension](https://www.postgresql.org/docs/18/ltree.html)
- [PostgreSQL Wiki - Recursive Queries](https://wiki.postgresql.org/wiki/Recursive_Queries)
- Joe Celko, *Trees and Hierarchies in SQL for Smarties* -- deep dive into adjacency list, nested sets, materialized path, and closure table models.
