# Module 05 -- Advanced Data Types

PostgreSQL goes far beyond the standard SQL types. Its rich type system lets you
model data more precisely, reduce the need for extra tables, and push validation
into the database itself. This module covers the types you will use most in
real-world applications: **arrays**, **JSON/JSONB**, **range types**, **enum
types**, **domain types**, and **composite types**.

> **Reference:** <https://www.postgresql.org/docs/18/datatype.html>

---

## 1. Arrays

PostgreSQL allows any column to hold a **variable-length, multidimensional
array** of any built-in or user-defined type. Our sample database already uses
arrays -- `products.tags` is `TEXT[]`.

> **Reference:** <https://www.postgresql.org/docs/18/arrays.html>

### 1.1 Declaration

```sql
-- Column declaration
CREATE TABLE example (
    ids    INT[],           -- one-dimensional integer array
    matrix INT[][],         -- two-dimensional (dimensions are not enforced)
    names  TEXT ARRAY       -- SQL-standard alternative syntax
);
```

PostgreSQL does **not** enforce declared array dimensions or sizes at runtime.
`INT[3]` and `INT[]` behave identically. The size is purely documentary.

### 1.2 Constructing arrays

```sql
-- Literal syntax (curly braces)
SELECT '{1,2,3}'::INT[];

-- ARRAY constructor (preferred in SQL)
SELECT ARRAY[1, 2, 3];

-- From a query (aggregate)
SELECT ARRAY_AGG(name) FROM categories WHERE parent_id IS NULL;

-- Multidimensional
SELECT ARRAY[[1,2],[3,4]];
```

### 1.3 Accessing elements and slices

PostgreSQL arrays are **1-based** by default.

```sql
-- Single element
SELECT tags[1] FROM products WHERE id = 1;   -- 'laptop'

-- Slice (inclusive on both ends)
SELECT tags[1:2] FROM products WHERE id = 1;  -- '{laptop,business}'

-- Array length and dimensions
SELECT
    array_length(tags, 1)   AS len,        -- number of elements in dimension 1
    array_dims(tags)        AS dims,       -- e.g. '[1:3]'
    cardinality(tags)       AS total       -- total elements across all dimensions
FROM products WHERE id = 1;
```

### 1.4 Modifying arrays

```sql
-- Append
SELECT ARRAY[1,2] || 3;                  -- {1,2,3}
SELECT array_append(ARRAY[1,2], 3);      -- {1,2,3}

-- Prepend
SELECT 0 || ARRAY[1,2];                  -- {0,1,2}
SELECT array_prepend(0, ARRAY[1,2]);     -- {0,1,2}

-- Concatenate
SELECT ARRAY[1,2] || ARRAY[3,4];         -- {1,2,3,4}

-- Remove element by value
SELECT array_remove(ARRAY[1,2,3,2], 2);  -- {1,3}

-- Replace
SELECT array_replace(ARRAY[1,2,3], 2, 20);  -- {1,20,3}

-- Update a single element (in an UPDATE statement)
UPDATE products SET tags[1] = 'notebook' WHERE id = 1;
```

### 1.5 Searching in arrays

```sql
-- Membership: is 'laptop' in the tags array?
SELECT * FROM products WHERE 'laptop' = ANY(tags);

-- All elements equal some value?
SELECT * FROM products WHERE 10 = ALL(ARRAY[10, 10, 10]);

-- Overlap: do the arrays share any element?
SELECT * FROM products WHERE tags && ARRAY['flagship', 'premium'];

-- Containment: does tags contain all of these?
SELECT * FROM products WHERE tags @> ARRAY['laptop', 'business'];

-- Is contained by
SELECT * FROM products WHERE tags <@ ARRAY['laptop', 'business', 'ultrabook', 'extra'];

-- Find position of a value
SELECT array_position(tags, 'business') FROM products WHERE id = 1;  -- 2

-- Find all positions
SELECT array_positions(ARRAY[1,3,1,3,1], 1);  -- {1,3,5}
```

### 1.6 Unnesting arrays (array → rows)

`unnest` expands an array into a set of rows -- essential for joining array
data with other tables.

```sql
-- Expand tags into rows
SELECT p.name, t.tag
FROM products p, unnest(p.tags) AS t(tag)
WHERE t.tag LIKE '%book%';

-- WITH ORDINALITY to preserve position
SELECT p.name, t.tag, t.pos
FROM products p, unnest(p.tags) WITH ORDINALITY AS t(tag, pos);
```

### 1.7 Useful array functions

| Function | Description |
|----------|-------------|
| `array_agg(expr)` | Aggregate values into an array |
| `unnest(arr)` | Expand array to rows |
| `array_length(arr, dim)` | Length along dimension |
| `cardinality(arr)` | Total element count |
| `array_position(arr, val)` | First index of value |
| `array_positions(arr, val)` | All indexes of value |
| `array_remove(arr, val)` | Remove all occurrences |
| `array_replace(arr, old, new)` | Replace all occurrences |
| `array_to_string(arr, delim)` | Join elements into text |
| `string_to_array(text, delim)` | Split text into array |

### 1.8 Indexing arrays

A **GIN index** accelerates the array operators `&&` (overlap), `@>` (contains),
and `<@` (is contained by):

```sql
CREATE INDEX idx_products_tags ON products USING GIN(tags);

-- These queries benefit from the GIN index:
SELECT * FROM products WHERE tags @> ARRAY['laptop'];
SELECT * FROM products WHERE tags && ARRAY['laptop', 'phone'];
```

The `= ANY(...)` operator does **not** use a GIN index. If you need indexed
element membership checks, rewrite as `@> ARRAY[value]`.

---

## 2. JSON and JSONB

PostgreSQL offers two JSON types:

| Feature | `json` | `jsonb` |
|---------|--------|---------|
| Storage | Raw text (preserves whitespace, key order, duplicates) | Binary decomposed form |
| Processing | Must re-parse on every access | No re-parsing needed |
| Indexing | No GIN support | GIN-indexable |
| Comparison | No equality operator | Supports `=`, `@>`, `?`, etc. |
| Write speed | Slightly faster (no conversion) | Slightly slower |
| Read speed | Slower | Faster |

**Rule of thumb:** use `jsonb` unless you have a specific reason to preserve
exact formatting. Our sample database uses `jsonb` for `products.metadata` and
`customers.address`.

> **Reference:** <https://www.postgresql.org/docs/18/datatype-json.html>

### 2.1 Creating JSON values

```sql
-- From a literal
SELECT '{"name": "Alice", "age": 30}'::jsonb;

-- Build from SQL values
SELECT jsonb_build_object('name', first_name, 'email', email)
FROM customers LIMIT 1;

-- Aggregate rows into a JSON array
SELECT jsonb_agg(jsonb_build_object('id', id, 'name', name))
FROM categories WHERE parent_id IS NULL;

-- Convert an entire row
SELECT to_jsonb(p.*) FROM products p WHERE id = 1;
```

### 2.2 Accessing values -- operators

| Operator | Return type | Description | Example |
|----------|-------------|-------------|---------|
| `->` | `jsonb` | Get by key or index (as JSON) | `metadata -> 'brand'` |
| `->>` | `text` | Get by key or index (as text) | `metadata ->> 'brand'` |
| `#>` | `jsonb` | Get by path (as JSON) | `metadata #> '{ports,0}'` |
| `#>>` | `text` | Get by path (as text) | `metadata #>> '{ports,0}'` |

```sql
-- Get the brand as text
SELECT name, metadata ->> 'brand' AS brand
FROM products WHERE category_id = 2;

-- Navigate nested structures
SELECT name, metadata #>> '{ports,0}' AS first_port
FROM products WHERE name = 'USB-C Hub 7-in-1';

-- Use in WHERE (compare as text)
SELECT name, price
FROM products
WHERE metadata ->> 'brand' = 'Apple';
```

### 2.3 JSONB subscripting (PostgreSQL 14+)

Since PostgreSQL 14 you can use familiar bracket syntax to access and update
JSONB values:

```sql
-- Read (returns jsonb)
SELECT metadata['brand'] FROM products WHERE id = 1;

-- Nested access
SELECT metadata['ports'][0] FROM products WHERE id = 5;

-- Update with subscript
UPDATE products
SET metadata['ram'] = '"32GB"'
WHERE id = 1;
```

**Important:** when writing a value through subscripting, it must be valid JSON.
For strings, wrap in double quotes: `'"32GB"'` not `'32GB'`.

### 2.4 Containment and existence operators (JSONB only)

| Operator | Description | Example |
|----------|-------------|---------|
| `@>` | Left contains right | `metadata @> '{"brand":"Apple"}'` |
| `<@` | Left is contained by right | `'{"brand":"Apple"}' <@ metadata` |
| `?` | Key/element exists | `metadata ? 'brand'` |
| `?|` | Any of these keys exist | `metadata ?| array['brand','model']` |
| `?&` | All of these keys exist | `metadata ?& array['brand','cpu']` |

```sql
-- Products by Apple
SELECT name FROM products WHERE metadata @> '{"brand": "Apple"}';

-- Products that have a 'cpu' key
SELECT name FROM products WHERE metadata ? 'cpu';

-- Products where ANC is true
SELECT name FROM products WHERE metadata @> '{"anc": true}';
```

### 2.5 JSONB modification operators

| Operator/Function | Description |
|-------------------|-------------|
| `||` | Concatenate / merge (top-level) |
| `-` (text) | Delete key |
| `-` (integer) | Delete array element by index |
| `#-` (path) | Delete by path |
| `jsonb_set(target, path, new_value [, create_if_missing])` | Set a value at a path |
| `jsonb_insert(target, path, new_value [, insert_after])` | Insert into array |
| `jsonb_strip_nulls(jsonb)` | Remove keys with null values |

```sql
-- Merge two objects (shallow)
SELECT '{"a":1}'::jsonb || '{"b":2}'::jsonb;    -- {"a":1,"b":2}

-- Remove a key
SELECT '{"a":1,"b":2}'::jsonb - 'a';            -- {"b":2}

-- Remove by path (nested)
SELECT '{"a":{"b":1,"c":2}}'::jsonb #- '{a,b}'; -- {"a":{"c":2}}

-- Set a nested value
SELECT jsonb_set(
    '{"a":{"b":1}}'::jsonb,
    '{a,b}',
    '42'
);  -- {"a": {"b": 42}}
```

### 2.6 Extracting data from JSON -- functions

```sql
-- Expand object to key-value rows
SELECT key, value
FROM products, jsonb_each(metadata)
WHERE id = 1;

-- Expand object to key-text_value rows
SELECT key, value
FROM products, jsonb_each_text(metadata)
WHERE id = 1;

-- Get all keys
SELECT jsonb_object_keys(metadata) FROM products WHERE id = 1;

-- Expand array to rows
SELECT jsonb_array_elements_text(metadata -> 'ports')
FROM products WHERE name = 'USB-C Hub 7-in-1';

-- typeof
SELECT jsonb_typeof(metadata -> 'anc') FROM products WHERE id = 7;  -- 'boolean'
```

### 2.7 JSON Path (jsonpath)

JSON Path is the SQL/JSON standard way to query JSON. It provides a powerful,
declarative language for extracting data from JSONB.

```sql
-- Basic path query: find brand
SELECT jsonb_path_query_first(metadata, '$.brand') FROM products WHERE id = 1;

-- Filter: products where pages > 400
SELECT name
FROM products
WHERE jsonb_path_exists(metadata, '$.pages ? (@ > 400)');

-- Extract all values matching a pattern
SELECT jsonb_path_query(metadata, '$.sizes[*]')
FROM products WHERE name = 'Classic Denim Jacket';
```

Key jsonpath functions:

| Function | Description |
|----------|-------------|
| `jsonb_path_exists(target, path)` | Does the path match anything? |
| `jsonb_path_query(target, path)` | All matches (set-returning) |
| `jsonb_path_query_first(target, path)` | First match only |
| `jsonb_path_query_array(target, path)` | All matches as a JSON array |

### 2.8 Indexing JSONB

PostgreSQL supports two GIN operator classes for JSONB:

**Default (`jsonb_ops`):**

```sql
CREATE INDEX idx_metadata ON products USING GIN(metadata);
```

Supports: `@>`, `?`, `?|`, `?&`, `@?`, `@@`

**Path-based (`jsonb_path_ops`):**

```sql
CREATE INDEX idx_metadata_path ON products USING GIN(metadata jsonb_path_ops);
```

Supports only `@>`, `@?`, `@@` but is smaller and faster for containment queries.

Our sample database already has this index:
```sql
CREATE INDEX idx_products_metadata ON products USING GIN(metadata jsonb_path_ops);
```

**Expression indexes** for specific keys:

```sql
-- Index a frequently queried key
CREATE INDEX idx_products_brand ON products ((metadata ->> 'brand'));

-- Now this query uses a btree index (faster than GIN for equality):
SELECT * FROM products WHERE metadata ->> 'brand' = 'Apple';
```

### 2.9 Designing JSON documents -- when to use JSONB

Use JSONB when:
- Data structure varies between rows (semi-structured data)
- You are storing external API responses
- Schema is evolving rapidly (prototyping)
- Data is read as a whole, rarely joined on individual fields

Use regular columns when:
- You query/filter on the value frequently
- Referential integrity (foreign keys) is needed
- You need aggregation or sorting on the value
- The structure is stable and well-known

---

## 3. Range Types

A **range type** represents a range of values of some element type. Ranges
natively handle concepts like "from January to March" or "between 10 and 20"
that otherwise require two columns and error-prone boundary logic.

> **Reference:** <https://www.postgresql.org/docs/18/rangetypes.html>

### 3.1 Built-in range types

| Type | Element type | Description |
|------|-------------|-------------|
| `int4range` | `integer` | Range of integers |
| `int8range` | `bigint` | Range of big integers |
| `numrange` | `numeric` | Range of numerics |
| `tsrange` | `timestamp without time zone` | Timestamp range |
| `tstzrange` | `timestamp with time zone` | Timestamp range with timezone |
| `daterange` | `date` | Date range |

Each range type has a corresponding **multirange** type (PostgreSQL 14+):
`int4multirange`, `datemultirange`, etc. A multirange is an ordered set of
non-overlapping ranges.

### 3.2 Constructing ranges

```sql
-- Square brackets = inclusive, parentheses = exclusive
SELECT '[1,10)'::int4range;        -- 1 <= x < 10
SELECT '(0,10]'::int4range;        -- 0 < x <= 10
SELECT '[2024-01-01,2024-12-31]'::daterange;

-- Constructor function (more readable)
SELECT int4range(1, 10);           -- default: '[1,10)' (lower inclusive, upper exclusive)
SELECT int4range(1, 10, '[]');     -- '[1,10]' (both inclusive)
SELECT numrange(1.5, 9.5, '()');   -- (1.5, 9.5) (both exclusive)

-- Unbounded ranges
SELECT int4range(5, NULL);         -- [5, ) -- 5 to infinity
SELECT numrange(NULL, 100);        -- (, 100) -- negative infinity to 100

-- Empty range
SELECT 'empty'::int4range;
```

**Canonical form:** discrete ranges (`int4range`, `daterange`) are converted to
a canonical form with inclusive lower bound and exclusive upper bound: `[)`.
So `'[1,10]'::int4range` becomes `'[1,11)'`.

### 3.3 Range operators

| Operator | Description | Example |
|----------|-------------|---------|
| `@>` | Contains element or range | `int4range(1,10) @> 5` |
| `<@` | Contained by | `5 <@ int4range(1,10)` |
| `&&` | Overlaps | `int4range(1,5) && int4range(3,8)` |
| `<<` | Strictly left of | `int4range(1,3) << int4range(5,8)` |
| `>>` | Strictly right of | `int4range(5,8) >> int4range(1,3)` |
| `&<` | Does not extend right of | |
| `&>` | Does not extend left of | |
| `-|-` | Adjacent | `int4range(1,5) -|- int4range(5,10)` |
| `+` | Union | `int4range(1,5) + int4range(3,8)` |
| `*` | Intersection | `int4range(1,8) * int4range(3,10)` |
| `-` | Difference | `int4range(1,10) - int4range(3,6)` |

```sql
-- Functions
SELECT lower(int4range(1, 10));           -- 1
SELECT upper(int4range(1, 10));           -- 10
SELECT isempty('empty'::int4range);       -- true
SELECT lower_inf(numrange(NULL, 100));    -- true (unbounded lower)
SELECT upper_inc('[1,10]'::int4range);    -- false (canonical form is [1,11))
```

### 3.4 Practical example: scheduling with ranges

```sql
-- Room booking with exclusion constraint
CREATE TABLE room_bookings (
    id        SERIAL PRIMARY KEY,
    room_id   INT NOT NULL,
    booked_at tstzrange NOT NULL,
    booked_by TEXT NOT NULL
);

-- Prevent overlapping bookings for the same room
-- (requires the btree_gist extension)
CREATE EXTENSION IF NOT EXISTS btree_gist;

ALTER TABLE room_bookings
    ADD CONSTRAINT no_overlap
    EXCLUDE USING GIST (room_id WITH =, booked_at WITH &&);
```

The `EXCLUDE` constraint prevents any two rows with the same `room_id` from
having overlapping `booked_at` ranges. This is much more powerful than
implementing overlap detection in application code.

### 3.5 Indexing ranges

GiST indexes support all range operators:

```sql
CREATE INDEX idx_bookings_range ON room_bookings USING GIST(booked_at);
```

SP-GiST indexes can be used for non-overlapping range data:

```sql
CREATE INDEX idx_bookings_spgist ON room_bookings USING SPGIST(booked_at);
```

---

## 4. Enum Types

An **enum type** defines a static, ordered set of values. It is ideal for
columns with a small, fixed set of allowed values -- like `status`,
`priority`, or `day_of_week`.

> **Reference:** <https://www.postgresql.org/docs/18/datatype-enum.html>

### 4.1 Creating and using enums

```sql
CREATE TYPE order_status AS ENUM (
    'pending', 'processing', 'shipped', 'delivered', 'cancelled'
);

CREATE TABLE orders_v2 (
    id     SERIAL PRIMARY KEY,
    status order_status NOT NULL DEFAULT 'pending'
);

INSERT INTO orders_v2 (status) VALUES ('shipped');

-- This fails: not a valid value
INSERT INTO orders_v2 (status) VALUES ('unknown');
-- ERROR: invalid input value for enum order_status: "unknown"
```

### 4.2 Ordering

Enum values are ordered by the sequence in which they were declared, **not**
alphabetically. This means comparisons and `ORDER BY` work on the logical
order:

```sql
SELECT 'pending'::order_status < 'shipped'::order_status;
-- true (because 'pending' was declared before 'shipped')
```

### 4.3 Modifying enums

```sql
-- Add a new value (PostgreSQL 9.1+)
ALTER TYPE order_status ADD VALUE 'returned' AFTER 'delivered';

-- Add before a specific value
ALTER TYPE order_status ADD VALUE 'awaiting_payment' BEFORE 'processing';

-- Rename a value (PostgreSQL 10+)
ALTER TYPE order_status RENAME VALUE 'cancelled' TO 'canceled';
```

**Warning:** you cannot remove values from an enum. Existing values are also
difficult to reorder. Design your enums carefully upfront.

### 4.4 Enum vs CHECK constraint

Our sample database uses a `CHECK` constraint for order status instead of an
enum:

```sql
-- Current approach (check constraint)
status TEXT NOT NULL CHECK (status IN ('pending','processing','shipped','delivered','cancelled'))
```

| Feature | Enum | CHECK + TEXT |
|---------|------|-------------|
| Type safety | Strong (compile-time-ish) | Weak (any text allowed until insert) |
| Storage | 4 bytes | Variable (text) |
| Adding values | `ALTER TYPE ... ADD VALUE` (DDL) | `ALTER TABLE ... DROP/ADD CONSTRAINT` |
| Removing values | Not possible | Drop and recreate constraint |
| Sorting | By declaration order | Alphabetical (unless custom) |
| Cross-table reuse | Yes (one type, many tables) | Must repeat or use domain |

Use enums when values are truly stable and you benefit from the ordering.
Use CHECK when values might change or you need simpler maintenance.

---

## 5. Domain Types

A **domain** is a user-defined type based on an existing type, with optional
constraints. Think of it as a reusable column definition.

> **Reference:** <https://www.postgresql.org/docs/18/domains.html>

### 5.1 Creating domains

```sql
-- Email must match a basic pattern
CREATE DOMAIN email_address AS TEXT
    CHECK (VALUE ~ '^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');

-- Positive amount
CREATE DOMAIN positive_amount AS NUMERIC(12,2)
    CHECK (VALUE > 0);

-- Non-empty text
CREATE DOMAIN non_empty_text AS TEXT
    CHECK (VALUE <> '')
    NOT NULL;

-- Use in table definitions
CREATE TABLE invoices (
    id       SERIAL PRIMARY KEY,
    email    email_address NOT NULL,
    amount   positive_amount NOT NULL
);
```

### 5.2 Domains vs CHECK constraints

The key advantage of a domain is **reusability**. If you have 10 tables that
all store email addresses, you define the validation once:

```sql
-- Instead of repeating this on every table:
email TEXT CHECK (email ~ '^...$')

-- Define once, use everywhere:
email email_address
```

### 5.3 Modifying domains

```sql
-- Add a constraint
ALTER DOMAIN positive_amount ADD CONSTRAINT max_amount CHECK (VALUE <= 1000000);

-- Drop a constraint
ALTER DOMAIN positive_amount DROP CONSTRAINT max_amount;

-- Rename
ALTER DOMAIN email_address RENAME TO email_addr;

-- Change default
ALTER DOMAIN positive_amount SET DEFAULT 0.01;
```

---

## 6. Composite Types

A **composite type** represents the structure of a row -- a list of field names
and their types. Every table automatically creates a composite type of the same
name, but you can also create them independently.

> **Reference:** <https://www.postgresql.org/docs/18/rowtypes.html>

### 6.1 Creating composite types

```sql
CREATE TYPE address AS (
    street  TEXT,
    city    TEXT,
    state   TEXT,
    zip     TEXT,
    country TEXT
);

CREATE TABLE suppliers (
    id      SERIAL PRIMARY KEY,
    name    TEXT NOT NULL,
    hq      address,
    billing address
);
```

### 6.2 Constructing composite values

```sql
-- ROW constructor
INSERT INTO suppliers (name, hq) VALUES (
    'Acme Corp',
    ROW('123 Main St', 'Portland', 'OR', '97201', 'US')
);

-- String literal syntax
INSERT INTO suppliers (name, hq) VALUES (
    'Beta Inc',
    '("456 Oak Ave","Seattle","WA","98101","US")'
);
```

### 6.3 Accessing fields

```sql
-- Use parentheses to disambiguate from table.column
SELECT (hq).street, (hq).city FROM suppliers;

-- In a WHERE clause
SELECT name FROM suppliers WHERE (hq).state = 'OR';

-- With a table qualifier
SELECT (s.hq).city FROM suppliers s;
```

### 6.4 Updating composite fields

```sql
-- Update a single field
UPDATE suppliers SET hq.zip = '97202' WHERE id = 1;

-- Replace the whole value
UPDATE suppliers SET hq = ROW('789 Elm St', 'Portland', 'OR', '97203', 'US')
WHERE id = 1;
```

### 6.5 Composite types vs JSONB

| Feature | Composite type | JSONB |
|---------|---------------|-------|
| Schema | Fixed, declared upfront | Flexible, no schema |
| Type checking | Each field is typed | Everything is JSON |
| Nested access | `(col).field` syntax | `->` / `->>` operators |
| Indexing | Limited (expression indexes) | GIN indexes |
| Flexibility | Rigid (ALTER TYPE to change) | Add keys anytime |

In practice, JSONB has largely replaced composite types for semi-structured
data because of its flexibility and indexing support. Composite types are still
useful for function return types and as building blocks for other types.

---

## Summary

| Type | Best for | Key operators | Index type |
|------|----------|---------------|------------|
| `TEXT[]` / `INT[]` | Tags, multi-value attributes | `@>`, `&&`, `= ANY()` | GIN |
| `jsonb` | Semi-structured, variable-schema data | `->`, `->>`, `@>`, `?`, `#>` | GIN |
| `int4range`, `daterange`, etc. | Intervals, scheduling, versioning | `@>`, `&&`, `-|-` | GiST / SP-GiST |
| `ENUM` | Small fixed value sets | `<`, `>`, `=` | B-tree (automatic) |
| `DOMAIN` | Reusable validated types | (inherits from base type) | (inherits) |
| `COMPOSITE` | Structured multi-field values | `(col).field` | Expression index |

---

## Further Reading

- [PostgreSQL 18 -- Arrays](https://www.postgresql.org/docs/18/arrays.html)
- [PostgreSQL 18 -- Array Functions and Operators](https://www.postgresql.org/docs/18/functions-array.html)
- [PostgreSQL 18 -- JSON Types](https://www.postgresql.org/docs/18/datatype-json.html)
- [PostgreSQL 18 -- JSON Functions and Operators](https://www.postgresql.org/docs/18/functions-json.html)
- [PostgreSQL 18 -- Range Types](https://www.postgresql.org/docs/18/rangetypes.html)
- [PostgreSQL 18 -- Range Functions and Operators](https://www.postgresql.org/docs/18/functions-range.html)
- [PostgreSQL 18 -- Enum Types](https://www.postgresql.org/docs/18/datatype-enum.html)
- [PostgreSQL 18 -- Domain Types](https://www.postgresql.org/docs/18/domains.html)
- [PostgreSQL 18 -- Composite Types](https://www.postgresql.org/docs/18/rowtypes.html)
