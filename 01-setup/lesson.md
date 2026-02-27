# Module 01 -- Environment Setup and psql Essentials

## 1. Starting the Docker Environment

The course runs on PostgreSQL 18 inside a Docker container. The `docker-compose.yml` at the
project root defines a single service called `postgres` with a container named `pg-course`.

Start the environment:

```bash
docker compose up -d
```

Verify the container is running:

```bash
docker ps --filter name=pg-course
```

Stop the environment when you are done:

```bash
docker compose down
```

> Data persists across restarts because it is stored in a named Docker volume (`pg_course_data`).
> To destroy the data and start fresh: `docker compose down -v`.

---

## 2. Connecting with psql

`psql` is the interactive terminal for PostgreSQL. It ships inside the official Docker image, so
you do not need to install anything locally.

Connect to the course database:

```bash
docker exec -it pg-course psql -U student -d course
```

Breakdown of the flags:

| Flag            | Meaning                                        |
| --------------- | ---------------------------------------------- |
| `docker exec`   | Run a command inside a running container        |
| `-it`           | Interactive + allocate a pseudo-TTY             |
| `pg-course`     | Container name (defined in `docker-compose.yml`)|
| `psql`          | The PostgreSQL client                           |
| `-U student`    | Connect as user `student`                       |
| `-d course`     | Connect to the `course` database                |

You should see a prompt like:

```
course=>
```

Type `\q` to quit psql at any time.

---

## 3. Essential psql Meta-Commands

Meta-commands start with a backslash (`\`). They are processed by psql itself, not by the
PostgreSQL server.

### 3.1 Listing Objects

| Command               | Description                                          |
| --------------------- | ---------------------------------------------------- |
| `\dt`                 | List user tables in the current schema               |
| `\dt+`                | Same, with sizes and descriptions                    |
| `\dt *.*`             | List tables in all schemas (including system)        |
| `\d tablename`        | Describe a table: columns, types, indexes, constraints |
| `\d+ tablename`       | Same, with storage info and column descriptions      |
| `\di`                 | List indexes                                         |
| `\di+`                | Same, with sizes                                     |
| `\dn`                 | List schemas                                         |
| `\df`                 | List functions                                       |
| `\df+`                | Same, with source code and extra details             |

Try this now:

```sql
\dt
\d products
\di
```

The `+` modifier adds extra detail (sizes, descriptions). The `S` modifier includes system
objects. Combine them: `\dtS+` shows all tables including system ones, with sizes.

### 3.2 Output Formatting

| Command               | Description                                          |
| --------------------- | ---------------------------------------------------- |
| `\x`                  | Toggle expanded (vertical) display                   |
| `\x auto`             | Expanded display only when the row is too wide       |
| `\pset format wrapped` | Wrap long lines instead of truncating              |
| `\pset null '(null)'` | Display NULL values as `(null)` instead of blank     |
| `\pset pager off`     | Disable the pager (useful in scripts)                |

Expanded display is essential when a table has many columns. Compare:

```sql
SELECT * FROM products LIMIT 1;
\x
SELECT * FROM products LIMIT 1;
\x
```

### 3.3 Timing and Performance

```sql
\timing
```

Toggles query execution timing on/off. When enabled, psql prints the elapsed time after every
query. Keep it on for the rest of the course -- it builds intuition about query cost.

```
course=> \timing
Timing is on.
course=> SELECT count(*) FROM products;
 count
-------
    20
(1 row)

Time: 1.234 ms
```

### 3.4 Editing and Running Files

| Command               | Description                                          |
| --------------------- | ---------------------------------------------------- |
| `\e`                  | Open the last query in your `$EDITOR`                |
| `\e filename.sql`     | Edit a file, then execute it on save/quit            |
| `\i filename.sql`     | Execute commands from a file                         |

To run the exercises file from inside psql:

```sql
\i /path/to/exercises.sql
```

Or from outside the container, pipe a file into psql:

```bash
docker exec -i pg-course psql -U student -d course < exercises.sql
```

---

## 4. System Catalogs Overview

PostgreSQL stores all metadata (tables, columns, indexes, functions, permissions, etc.) in
regular tables called **system catalogs**. There are two ways to access this metadata:

### 4.1 pg_catalog

The `pg_catalog` schema contains PostgreSQL's internal system catalogs. These are
PostgreSQL-specific and expose every detail about the database internals.

Key tables:

| Catalog              | What it stores                                      |
| -------------------- | --------------------------------------------------- |
| `pg_class`           | Tables, indexes, sequences, views, and other relations |
| `pg_attribute`       | Columns of all tables                               |
| `pg_namespace`       | Schemas                                             |
| `pg_index`           | Index definitions                                   |
| `pg_constraint`      | CHECK, UNIQUE, PRIMARY KEY, FOREIGN KEY constraints |
| `pg_proc`            | Functions and procedures                            |
| `pg_type`            | Data types                                          |
| `pg_stat_user_tables`| Cumulative statistics for user tables               |
| `pg_stat_user_indexes`| Cumulative statistics for user indexes             |
| `pg_settings`        | Server configuration parameters                     |

### 4.2 information_schema

The `information_schema` is a SQL-standard set of views that wraps `pg_catalog` in a portable
interface. If you need queries that work across different database systems, use
`information_schema`. If you need PostgreSQL-specific details (sizes, OIDs, storage parameters),
use `pg_catalog`.

Key views:

| View                        | What it shows                          |
| --------------------------- | -------------------------------------- |
| `information_schema.tables`  | Tables and views                       |
| `information_schema.columns` | Column definitions                     |
| `information_schema.table_constraints` | Constraints                  |
| `information_schema.schemata`| Schemas                                |
| `information_schema.routines`| Functions and procedures               |

---

## 5. Useful Catalog Queries

These are queries you will use throughout the course. Bookmark this section.

### 5.1 List All User Tables with Row Counts and Sizes

```sql
SELECT
    schemaname,
    relname                                   AS table_name,
    n_live_tup                                AS estimated_rows,
    pg_size_pretty(pg_total_relation_size(relid)) AS total_size,
    pg_size_pretty(pg_relation_size(relid))       AS table_size,
    pg_size_pretty(pg_indexes_size(relid))        AS indexes_size
FROM pg_stat_user_tables
ORDER BY pg_total_relation_size(relid) DESC;
```

### 5.2 List All Indexes with Sizes and Usage

```sql
SELECT
    schemaname,
    relname        AS table_name,
    indexrelname   AS index_name,
    idx_scan       AS times_used,
    pg_size_pretty(pg_relation_size(indexrelid)) AS index_size
FROM pg_stat_user_indexes
ORDER BY pg_relation_size(indexrelid) DESC;
```

### 5.3 Database Total Size

```sql
SELECT pg_size_pretty(pg_database_size(current_database())) AS db_size;
```

### 5.4 List Columns for a Specific Table

```sql
SELECT
    column_name,
    data_type,
    is_nullable,
    column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name   = 'products'
ORDER BY ordinal_position;
```

### 5.5 List All Foreign Keys

```sql
SELECT
    tc.table_name,
    kcu.column_name,
    ccu.table_name  AS foreign_table,
    ccu.column_name AS foreign_column
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
    ON tc.constraint_name = kcu.constraint_name
    AND tc.table_schema   = kcu.table_schema
JOIN information_schema.constraint_column_usage ccu
    ON tc.constraint_name = ccu.constraint_name
    AND tc.table_schema   = ccu.table_schema
WHERE tc.constraint_type = 'FOREIGN KEY'
  AND tc.table_schema    = 'public'
ORDER BY tc.table_name, kcu.column_name;
```

### 5.6 Check Installed Extensions

```sql
SELECT extname, extversion FROM pg_extension ORDER BY extname;
```

---

## 6. The Course Schema at a Glance

The sample database models an e-commerce domain:

```
categories  (id, name, parent_id, created_at)
products    (id, name, category_id, price, stock, tags, metadata, search_vec, created_at)
customers   (id, first_name, last_name, email, address, created_at)
orders      (id, customer_id, status, total, placed_at, shipped_at, delivered_at)
order_items (id, order_id, product_id, quantity, unit_price)
reviews     (id, product_id, customer_id, rating, title, body, created_at)
employees   (id, name, title, manager_id, department, salary, hired_at)
audit_log   (id, table_name, operation, row_id, old_data, new_data, changed_at, changed_by)
```

There is also one pre-built view: `order_summary`.

Run `\dt` and `\d products` now to see it live.

---

## Further Reading

- [psql -- PostgreSQL interactive terminal (PG 18)](https://www.postgresql.org/docs/18/app-psql.html)
- [System Catalogs (PG 18)](https://www.postgresql.org/docs/18/catalogs.html)
- [The information_schema (PG 18)](https://www.postgresql.org/docs/18/information-schema.html)
- [System Administration Functions -- Database Object Size Functions (PG 18)](https://www.postgresql.org/docs/18/functions-admin.html#FUNCTIONS-ADMIN-DBSIZE)
- [The Statistics Collector (PG 18)](https://www.postgresql.org/docs/18/monitoring-stats.html)
- [pg_stat_statements (PG 18)](https://www.postgresql.org/docs/18/pgstatstatements.html)
