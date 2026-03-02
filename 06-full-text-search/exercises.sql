-- =============================================================
-- Module 06 -- Full-Text Search: Exercises
-- =============================================================
-- Work against the e-commerce sample database.
-- products.search_vec is a pre-built tsvector column with a
-- GIN index (idx_products_search).
-- Write your query below each exercise description.
-- =============================================================


-- -------------------------------------------------------------
-- Exercise 1: Basic text match
-- -------------------------------------------------------------
-- Find all products whose search_vec matches the term 'laptop'.
-- Return: name, price.
-- Order by price DESC.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 2: Boolean query with to_tsquery
-- -------------------------------------------------------------
-- Find products matching 'book AND programming' using
-- to_tsquery with the 'english' configuration.
-- Return: name, price.
-- Order by name.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 3: OR query and ranking
-- -------------------------------------------------------------
-- Search for products matching 'laptop OR phone' and rank the
-- results using ts_rank_cd.
-- Return: name, price, rank (rounded to 4 decimal places).
-- Order by rank DESC.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 4: Phrase search
-- -------------------------------------------------------------
-- Find products that match the phrase 'cast iron' using
-- phraseto_tsquery.
-- Note: search_vec was built from (name || tags), so this
-- tests adjacent-word matching.
-- Return: name.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 5: websearch_to_tsquery
-- -------------------------------------------------------------
-- Use websearch_to_tsquery to search for: fiction -programming
-- (fiction but NOT programming).
-- Return: name, price.
-- Order by name.
-- Hint: you may need to build a tsvector on-the-fly from
--   name || ' ' || array_to_string(tags, ' ')
--   since the stored search_vec may not include 'fiction'.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 6: Weighted search
-- -------------------------------------------------------------
-- Build a weighted tsvector for each product where:
--   - name gets weight 'A'
--   - tags (as text) get weight 'B'
-- Then search for 'ergonomic' and rank results using
-- ts_rank_cd with the weighted vector.
-- Return: name, rank (rounded to 4 decimal places).
-- Order by rank DESC.
-- Only include matching products.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 7: ts_headline -- highlighting results
-- -------------------------------------------------------------
-- Search for 'laptop' in products and produce a headline
-- from the product name + tags.
-- Use ts_headline with options:
--   StartSel=<<, StopSel=>>, MaxWords=15, MinWords=3
-- Return: name, headline.
-- Order by name.
-- Only include matching products.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 8: Prefix matching
-- -------------------------------------------------------------
-- Find all products whose search_vec matches the prefix
-- 'pro' (i.e., should match 'programming', 'pro', etc.).
-- Use to_tsquery with the :* prefix syntax.
-- Return: name.
-- Order by name.
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 9: Full-text search on reviews
-- -------------------------------------------------------------
-- Search review titles and bodies for the phrase 'best' AND
-- any form of 'invest' (investment, investing, invested...).
-- Build the tsvector on-the-fly from:
--   coalesce(title, '') || ' ' || coalesce(body, '')
-- Return: product_id, title, rating.
-- Order by rating DESC, title.
-- Hint: use to_tsquery('english', 'best & invest:*')
-- -------------------------------------------------------------




-- -------------------------------------------------------------
-- Exercise 10: Combining FTS with pg_trgm
-- -------------------------------------------------------------
-- Simulate a typo-tolerant product search.
-- a) Use pg_trgm's similarity function to find products
--    whose name is similar to the misspelled word 'ergonmic'
--    (missing the 'o'). Use a similarity threshold of 0.2.
--    Return: name, similarity_score (rounded to 2 decimals).
--    Order by similarity_score DESC.
--
-- b) Then do a standard FTS search for 'ergonomic' on
--    search_vec and compare the results.
--    Return: name.
--    Order by name.
-- -------------------------------------------------------------

-- Part a)



-- Part b)



-- =============================================================
-- SOLUTIONS
-- =============================================================
/*

-- Exercise 1:
SELECT name, price
FROM products
WHERE search_vec @@ to_tsquery('english', 'laptop')
ORDER BY price DESC;


-- Exercise 2:
SELECT name, price
FROM products
WHERE search_vec @@ to_tsquery('english', 'book & programming')
ORDER BY name;


-- Exercise 3:
SELECT name, price,
       ROUND(ts_rank_cd(search_vec, to_tsquery('english', 'laptop | phone'))::numeric, 4) AS rank
FROM products
WHERE search_vec @@ to_tsquery('english', 'laptop | phone')
ORDER BY rank DESC;


-- Exercise 4:
SELECT name
FROM products
WHERE search_vec @@ phraseto_tsquery('english', 'cast iron');


-- Exercise 5:
SELECT name, price
FROM products
WHERE to_tsvector('english', name || ' ' || coalesce(array_to_string(tags, ' '), ''))
      @@ websearch_to_tsquery('english', 'fiction -programming')
ORDER BY name;


-- Exercise 6:
SELECT name,
       ROUND(ts_rank_cd(
           setweight(to_tsvector('english', name), 'A') ||
           setweight(to_tsvector('english', coalesce(array_to_string(tags, ' '), '')), 'B'),
           to_tsquery('english', 'ergonomic')
       )::numeric, 4) AS rank
FROM products
WHERE (setweight(to_tsvector('english', name), 'A') ||
       setweight(to_tsvector('english', coalesce(array_to_string(tags, ' '), '')), 'B'))
      @@ to_tsquery('english', 'ergonomic')
ORDER BY rank DESC;


-- Exercise 7:
SELECT name,
       ts_headline('english',
           name || ' ' || coalesce(array_to_string(tags, ' '), ''),
           to_tsquery('english', 'laptop'),
           'StartSel=<<, StopSel=>>, MaxWords=15, MinWords=3'
       ) AS headline
FROM products
WHERE search_vec @@ to_tsquery('english', 'laptop')
ORDER BY name;


-- Exercise 8:
SELECT name
FROM products
WHERE search_vec @@ to_tsquery('english', 'pro:*')
ORDER BY name;


-- Exercise 9:
SELECT product_id, title, rating
FROM reviews
WHERE to_tsvector('english', coalesce(title, '') || ' ' || coalesce(body, ''))
      @@ to_tsquery('english', 'best & invest:*')
ORDER BY rating DESC, title;


-- Exercise 10:

-- Part a)
SELECT name,
       ROUND(similarity(name, 'ergonmic')::numeric, 2) AS similarity_score
FROM products
WHERE similarity(name, 'ergonmic') > 0.2
ORDER BY similarity_score DESC;

-- Part b)
SELECT name
FROM products
WHERE search_vec @@ to_tsquery('english', 'ergonomic')
ORDER BY name;

*/
