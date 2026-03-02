-- =============================================================
-- Module 05 -- Advanced Data Types: Exercises
-- =============================================================
-- Work against the e-commerce sample database.
-- Write your query below each exercise description.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Array searching -- products by tag
-- -------------------------------------------------------------
-- Find all products that have the tag 'flagship'.
-- Use the ANY operator.
-- Return: name, price, tags.
-- Order by price DESC.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: Array containment
-- -------------------------------------------------------------
-- Find products whose tags contain BOTH 'book' AND
-- 'programming'.
-- Use the @> (contains) operator.
-- Return: name, tags.
-- Order by name.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: Array overlap
-- -------------------------------------------------------------
-- Find products whose tags overlap with the set
-- {'kitchen', 'furniture'} (i.e., have at least one of those
-- tags).
-- Use the && operator.
-- Return: name, price, tags.
-- Order by name.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 4: Unnesting arrays
-- -------------------------------------------------------------
-- Produce a report showing each unique tag and how many
-- products have that tag.
-- Use unnest to expand products.tags, then group and count.
-- Return: tag, product_count.
-- Order by product_count DESC, tag.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: JSONB extraction -- product brands
-- -------------------------------------------------------------
-- List each product's brand from the metadata JSONB column.
-- Only include products that have a 'brand' key in metadata.
-- Return: name, brand (as TEXT, not JSONB).
-- Order by brand, name.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: JSONB containment
-- -------------------------------------------------------------
-- Find all products made by Apple using the @> containment
-- operator on the metadata column.
-- Return: name, price.
-- Order by price DESC.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 7: JSONB nested access
-- -------------------------------------------------------------
-- For the product 'USB-C Hub 7-in-1', extract the list of
-- ports from its metadata.
-- Return each port as a separate row (TEXT, not JSONB).
-- Hint: use jsonb_array_elements_text on metadata -> 'ports'.
-- Order: keep the original array order.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 8: JSONB aggregation -- customer city distribution
-- -------------------------------------------------------------
-- Count how many customers live in each city.
-- Extract the city from the customers.address JSONB column.
-- Return: city, customer_count.
-- Order by customer_count DESC, city.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 9: JSONB path queries
-- -------------------------------------------------------------
-- Find all books (products in category_id = 11 or whose tags
-- contain 'book') that have more than 400 pages.
-- The page count is stored in metadata as the 'pages' key.
-- Use jsonb_path_exists with a jsonpath filter expression.
-- Return: name, pages (as integer).
-- Order by pages DESC.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 10: Combining arrays and JSONB
-- -------------------------------------------------------------
-- Create a report showing each category and the set of
-- distinct brands found in products belonging to that
-- category.
-- Use metadata ->> 'brand' to extract the brand and
-- array_agg(DISTINCT ...) to collect them.
-- Only include categories that have products with a brand.
-- Return: category_name, brands (as a sorted text array).
-- Order by category_name.
-- Hint: use ORDER BY inside array_agg to sort the array.
-- -------------------------------------------------------------



-- =============================================================
-- PART B: Range, Enum, Domain, and Composite Types
-- =============================================================
-- The exercises below create temporary objects for practice.
-- They are self-contained and do not modify the sample data.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 11: Range types -- basic containment
-- -------------------------------------------------------------
-- a) Create a table called `promotions` with columns:
--      id SERIAL PRIMARY KEY
--      product_id INT
--      discount_pct NUMERIC(5,2)
--      valid_during DATERANGE NOT NULL
-- b) Insert three rows:
--      Product 1, 15% off, Jan 1 – Jan 31 2024 (inclusive)
--      Product 2, 20% off, Jan 15 – Feb 15 2024 (inclusive)
--      Product 3, 10% off, Mar 1 – Mar 31 2024 (inclusive)
-- c) Write a query to find all promotions active on
--    '2024-01-20' using the @> (contains element) operator.
--    Return: product_id, discount_pct, valid_during.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 12: Range types -- overlap and exclusion
-- -------------------------------------------------------------
-- Using the promotions table from Exercise 11:
-- a) Find all pairs of promotions whose date ranges overlap
--    (&&). Return: promo1_id, promo2_id, overlap (intersection).
--    Only show each pair once (p1.id < p2.id).
-- b) Add an exclusion constraint that prevents the same
--    product_id from having overlapping valid_during ranges.
--    (Hint: CREATE EXTENSION IF NOT EXISTS btree_gist first,
--     then use EXCLUDE USING GIST.)
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 13: Enum types -- creating and using
-- -------------------------------------------------------------
-- a) Create an enum type called `priority_level` with values:
--    'low', 'medium', 'high', 'critical'
-- b) Create a table `support_tickets` with:
--      id SERIAL PRIMARY KEY
--      subject TEXT NOT NULL
--      priority priority_level NOT NULL DEFAULT 'medium'
--      created_at TIMESTAMPTZ DEFAULT now()
-- c) Insert three tickets:
--      'Password reset'     priority 'low'
--      'Cannot checkout'    priority 'high'
--      'System down'        priority 'critical'
-- d) Write a query that returns all tickets ordered by priority
--    from most urgent to least (critical first).
--    Hint: enum ordering follows declaration order, so you need
--    DESC ordering.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 14: Enum types -- comparison and ALTER TYPE
-- -------------------------------------------------------------
-- Using the types from Exercise 13:
-- a) Write a query to find all tickets with priority >= 'high'.
--    Return: subject, priority.
-- b) Add a new value 'urgent' between 'high' and 'critical'
--    using ALTER TYPE ... ADD VALUE ... BEFORE.
-- c) Insert a ticket: 'Slow queries' with priority 'urgent'.
-- d) Query all tickets ordered by priority DESC again to verify
--    the new value is in the correct position.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 15: Domain types -- reusable validation
-- -------------------------------------------------------------
-- a) Create a domain called `rating_score` based on INT with a
--    CHECK constraint that the value is between 1 and 5.
-- b) Create a domain called `email_addr` based on TEXT with a
--    CHECK that the value contains '@'.
-- c) Create a table `feedback` with:
--      id SERIAL PRIMARY KEY
--      email email_addr NOT NULL
--      score rating_score NOT NULL
--      comment TEXT
-- d) Insert a valid row ('user@test.com', 4, 'Great course!').
-- e) Attempt to insert an invalid row ('bad-email', 6, 'Oops')
--    and observe the error (write the INSERT and comment it out
--    with a note about which constraint fails).
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 16: Composite types -- structured fields
-- -------------------------------------------------------------
-- a) Create a composite type called `dimensions` with fields:
--      length_cm NUMERIC(8,2)
--      width_cm  NUMERIC(8,2)
--      height_cm NUMERIC(8,2)
-- b) Create a table `packages` with:
--      id SERIAL PRIMARY KEY
--      label TEXT NOT NULL
--      size dimensions NOT NULL
--      weight_kg NUMERIC(6,2)
-- c) Insert two rows:
--      'Small box',  (30, 20, 15),     2.5 kg
--      'Large crate', (120, 80, 60),  45.0 kg
-- d) Write a query that returns label, each dimension field
--    separately, and a computed volume_cm3 (l * w * h).
--    Order by volume descending.
-- -------------------------------------------------------------




-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1:
SELECT name, price, tags
FROM products
WHERE 'flagship' = ANY(tags)
ORDER BY price DESC;


-- Exercise 2:
SELECT name, tags
FROM products
WHERE tags @> ARRAY['book', 'programming']
ORDER BY name;


-- Exercise 3:
SELECT name, price, tags
FROM products
WHERE tags && ARRAY['kitchen', 'furniture']
ORDER BY name;


-- Exercise 4:
SELECT
    unnest(tags) AS tag,
    COUNT(*)     AS product_count
FROM products
GROUP BY tag
ORDER BY product_count DESC, tag;


-- Exercise 5:
SELECT
    name,
    metadata ->> 'brand' AS brand
FROM products
WHERE metadata ? 'brand'
ORDER BY brand, name;


-- Exercise 6:
SELECT name, price
FROM products
WHERE metadata @> '{"brand": "Apple"}'::JSONB
ORDER BY price DESC;


-- Exercise 7:
SELECT jsonb_array_elements_text(metadata -> 'ports') AS port
FROM products
WHERE name = 'USB-C Hub 7-in-1';


-- Exercise 8:
SELECT
    address ->> 'city' AS city,
    COUNT(*)           AS customer_count
FROM customers
GROUP BY address ->> 'city'
ORDER BY customer_count DESC, city;


-- Exercise 9:
SELECT
    name,
    (metadata ->> 'pages')::INT AS pages
FROM products
WHERE jsonb_path_exists(metadata, '$.pages ? (@ > 400)')
ORDER BY pages DESC;


-- Exercise 10:
SELECT
    c.name AS category_name,
    ARRAY_AGG(DISTINCT p.metadata ->> 'brand' ORDER BY p.metadata ->> 'brand') AS brands
FROM categories c
JOIN products p ON p.category_id = c.id
WHERE p.metadata ? 'brand'
GROUP BY c.name
ORDER BY c.name;


-- Exercise 11:
-- a) Create the promotions table
CREATE TABLE promotions (
    id          SERIAL PRIMARY KEY,
    product_id  INT,
    discount_pct NUMERIC(5,2),
    valid_during DATERANGE NOT NULL
);

-- b) Insert sample promotions
INSERT INTO promotions (product_id, discount_pct, valid_during) VALUES
    (1, 15.00, '[2024-01-01, 2024-01-31]'::daterange),
    (2, 20.00, '[2024-01-15, 2024-02-15]'::daterange),
    (3, 10.00, '[2024-03-01, 2024-03-31]'::daterange);

-- c) Find promotions active on 2024-01-20
SELECT product_id, discount_pct, valid_during
FROM promotions
WHERE valid_during @> '2024-01-20'::date;


-- Exercise 12:
-- a) Find overlapping promotion pairs
SELECT
    p1.id AS promo1_id,
    p2.id AS promo2_id,
    p1.valid_during * p2.valid_during AS overlap
FROM promotions p1
JOIN promotions p2 ON p1.id < p2.id
WHERE p1.valid_during && p2.valid_during;

-- b) Add exclusion constraint
CREATE EXTENSION IF NOT EXISTS btree_gist;

ALTER TABLE promotions
    ADD CONSTRAINT no_product_overlap
    EXCLUDE USING GIST (product_id WITH =, valid_during WITH &&);


-- Exercise 13:
-- a) Create enum type
CREATE TYPE priority_level AS ENUM ('low', 'medium', 'high', 'critical');

-- b) Create support_tickets table
CREATE TABLE support_tickets (
    id         SERIAL PRIMARY KEY,
    subject    TEXT NOT NULL,
    priority   priority_level NOT NULL DEFAULT 'medium',
    created_at TIMESTAMPTZ DEFAULT now()
);

-- c) Insert tickets
INSERT INTO support_tickets (subject, priority) VALUES
    ('Password reset',  'low'),
    ('Cannot checkout',  'high'),
    ('System down',      'critical');

-- d) Query ordered by priority (most urgent first)
SELECT subject, priority
FROM support_tickets
ORDER BY priority DESC;


-- Exercise 14:
-- a) Tickets with priority >= 'high'
SELECT subject, priority
FROM support_tickets
WHERE priority >= 'high';

-- b) Add 'urgent' between 'high' and 'critical'
ALTER TYPE priority_level ADD VALUE 'urgent' BEFORE 'critical';

-- c) Insert a ticket with the new priority
INSERT INTO support_tickets (subject, priority) VALUES
    ('Slow queries', 'urgent');

-- d) Verify ordering
SELECT subject, priority
FROM support_tickets
ORDER BY priority DESC;


-- Exercise 15:
-- a) Create rating_score domain
CREATE DOMAIN rating_score AS INT
    CHECK (VALUE BETWEEN 1 AND 5);

-- b) Create email_addr domain
CREATE DOMAIN email_addr AS TEXT
    CHECK (VALUE LIKE '%@%');

-- c) Create feedback table
CREATE TABLE feedback (
    id      SERIAL PRIMARY KEY,
    email   email_addr NOT NULL,
    score   rating_score NOT NULL,
    comment TEXT
);

-- d) Valid insert
INSERT INTO feedback (email, score, comment)
VALUES ('user@test.com', 4, 'Great course!');

-- e) Invalid insert (fails: email has no '@' AND score > 5)
-- INSERT INTO feedback (email, score, comment)
-- VALUES ('bad-email', 6, 'Oops');
-- ERROR: value for domain rating_score violates check constraint


-- Exercise 16:
-- a) Create composite type
CREATE TYPE dimensions AS (
    length_cm NUMERIC(8,2),
    width_cm  NUMERIC(8,2),
    height_cm NUMERIC(8,2)
);

-- b) Create packages table
CREATE TABLE packages (
    id        SERIAL PRIMARY KEY,
    label     TEXT NOT NULL,
    size      dimensions NOT NULL,
    weight_kg NUMERIC(6,2)
);

-- c) Insert rows
INSERT INTO packages (label, size, weight_kg) VALUES
    ('Small box',   ROW(30, 20, 15),    2.5),
    ('Large crate', ROW(120, 80, 60),  45.0);

-- d) Query with individual fields and computed volume
SELECT
    label,
    (size).length_cm,
    (size).width_cm,
    (size).height_cm,
    (size).length_cm * (size).width_cm * (size).height_cm AS volume_cm3
FROM packages
ORDER BY volume_cm3 DESC;

*/
