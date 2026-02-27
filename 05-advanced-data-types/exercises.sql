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


