# Module 06 -- Full-Text Search

PostgreSQL has a built-in full-text search engine. No external service required.
It parses documents into tokens, normalises them into **lexemes** (root word
forms), and stores them in a compact, indexable structure. You can then query
using boolean logic, phrase matching, ranking, and highlighting -- all in SQL.

Our sample database already has a `search_vec` tsvector column on `products`,
along with a GIN index. This module teaches you how it all works.

> **Reference:** <https://www.postgresql.org/docs/18/textsearch.html>

---

## 1. Core Data Types

### tsvector -- the document

A `tsvector` is a sorted list of **lexemes** (normalised words) with optional
positional information. Stop words (`a`, `the`, `on`, etc.) are removed, and
words are reduced to their root form.

```sql
-- Raw cast (no normalisation!)
SELECT 'fat cats ate fat rats'::tsvector;
-- 'ate' 'cats' 'fat' 'rats'

-- Normalised with to_tsvector (the right way)
SELECT to_tsvector('english', 'fat cats ate fat rats');
-- 'ate':3 'cat':2 'fat':1,4 'rat':5
```

Notice how `to_tsvector` normalises `cats` → `cat` and `rats` → `rat`, and
records the position of each occurrence.

### tsquery -- the search query

A `tsquery` contains search terms combined with boolean operators:

| Operator | Meaning | Example |
|----------|---------|---------|
| `&` | AND -- both must appear | `'fat & rat'::tsquery` |
| `\|` | OR -- at least one must appear | `'fat \| rat'::tsquery` |
| `!` | NOT -- must not appear | `'fat & !rat'::tsquery` |
| `<->` | FOLLOWED BY -- adjacent, in order | `'fat <-> rat'::tsquery` |
| `<N>` | FOLLOWED BY with N positions gap | `'fat <2> rat'::tsquery` |

**Operator precedence** (loosest to tightest): `|`, `&`, `<->`, `!`

### The @@ match operator

Returns `true` if a `tsvector` matches a `tsquery`:

```sql
SELECT to_tsvector('english', 'fat cats ate fat rats')
    @@ to_tsquery('english', 'fat & rat');
-- true
```

Supported forms:

| Expression | Behaviour |
|------------|-----------|
| `tsvector @@ tsquery` | Standard match |
| `tsquery @@ tsvector` | Same (commutative) |
| `text @@ tsquery` | Implicitly applies `to_tsvector(text)` |
| `text @@ text` | Implicitly applies `to_tsvector(left) @@ plainto_tsquery(right)` |

---

## 2. Building Queries -- the tsquery Functions

PostgreSQL offers four functions to create `tsquery` values from text. Each one
handles operator syntax differently.

### to_tsquery -- full control

Expects pre-formatted text with explicit operators. Normalises each term.

```sql
SELECT to_tsquery('english', 'Fat & Rats');
-- 'fat' & 'rat'

-- Prefix matching with :*
SELECT to_tsquery('english', 'super:*');
-- 'super':*    (matches 'superb', 'superman', 'supernovae', ...)

-- Weight restriction
SELECT to_tsquery('english', 'Fat:AB & Rats:C');
-- 'fat':AB & 'rat':C
```

### plainto_tsquery -- simple AND search

Takes plain text, inserts `&` between all words. No special syntax recognised.

```sql
SELECT plainto_tsquery('english', 'The Fat Rats');
-- 'fat' & 'rat'    ('The' is a stop word, removed)
```

### phraseto_tsquery -- exact phrase

Inserts `<->` (followed-by) between words. Handles stop words by adjusting
the distance:

```sql
SELECT phraseto_tsquery('english', 'the cats ate the rats');
-- 'cat' <-> 'ate' <2> 'rat'
-- (stop word 'the' before 'rats' increases distance to 2)
```

### websearch_to_tsquery -- web-style search

Familiar syntax for end users. Never raises a syntax error.

```sql
SELECT websearch_to_tsquery('english', '"fat rat" or cat');
-- 'fat' <-> 'rat' | 'cat'

SELECT websearch_to_tsquery('english', 'signal -"segmentation fault"');
-- 'signal' & !( 'segment' <-> 'fault' )
```

| Feature | `to_tsquery` | `plainto_tsquery` | `phraseto_tsquery` | `websearch_to_tsquery` |
|---------|-------------|-------------------|--------------------|-----------------------|
| `&`, `\|`, `!` operators | Yes | No | No | Via `OR` and `-` |
| Phrase matching | `<->` manual | No | Automatic | `"quoted text"` |
| Prefix matching `:*` | Yes | No | No | No |
| Weight labels `:AB` | Yes | No | No | No |
| Syntax errors possible | Yes | No | No | No |

---

## 3. Text Search Configurations

A **configuration** determines how text is parsed and which dictionaries are
used to normalise tokens. PostgreSQL ships with configurations for many
languages.

```sql
-- Show available configurations
SELECT cfgname FROM pg_ts_config;

-- Show current default
SHOW default_text_search_config;
```

The `english` configuration:
1. **Parses** text into words, numbers, emails, URLs, etc.
2. **Removes** English stop words (`a`, `the`, `is`, `on`, etc.)
3. **Stems** words using the Snowball stemmer (`running` → `run`).

Always pass the configuration explicitly to `to_tsvector()` and
`to_tsquery()` when you want index-aware queries:

```sql
-- Explicit (recommended for indexed searches)
to_tsvector('english', body)

-- Implicit (uses default_text_search_config -- may not match index)
to_tsvector(body)
```

---

## 4. Weighting Lexemes

You can assign weights **A**, **B**, **C**, or **D** (default) to lexemes using
`setweight`. This lets you boost matches in specific parts of a document (e.g.,
title > body).

```sql
-- Combine title (weight A) and tags (weight B) into a single tsvector
SELECT
    setweight(to_tsvector('english', name), 'A') ||
    setweight(to_tsvector('english', array_to_string(tags, ' ')), 'B')
    AS weighted_vector
FROM products WHERE id = 1;
```

Weights are used by the ranking functions to score matches differently.

---

## 5. Ranking Results

Matching alone does not tell you which results are *best*. PostgreSQL provides
two ranking functions.

### ts_rank -- frequency-based

```sql
ts_rank([ weights float4[], ] vector tsvector, query tsquery [, normalization int ])
```

Scores based on how often the query terms appear in the document.

### ts_rank_cd -- cover density

```sql
ts_rank_cd([ weights float4[], ] vector tsvector, query tsquery [, normalization int ])
```

Additionally considers the **proximity** of matching lexemes. Generally produces
better results for multi-term queries.

### Weight array

Default weights: `{D=0.1, C=0.2, B=0.4, A=1.0}`

```sql
-- Custom weights: boost title (A) heavily
SELECT name,
       ts_rank_cd('{0.1, 0.2, 0.4, 1.0}', search_vec, query) AS rank
FROM products, to_tsquery('english', 'laptop') query
WHERE search_vec @@ query
ORDER BY rank DESC;
```

### Normalisation options (bitmask)

| Value | Effect |
|-------|--------|
| `0` | Default -- ignore document length |
| `1` | Divide by `1 + ln(document length)` |
| `2` | Divide by document length |
| `8` | Divide by number of unique words |
| `16` | Divide by `1 + ln(unique words)` |
| `32` | Divide by `rank + 1` (scales result to 0..1) |

Combine with `|`: e.g., `2|4` applies both normalisations.

```sql
-- Normalised ranking (divide by document length + scale to 0..1)
SELECT name,
       ts_rank_cd(search_vec, to_tsquery('english', 'laptop'), 32) AS rank
FROM products
WHERE search_vec @@ to_tsquery('english', 'laptop')
ORDER BY rank DESC;
```

---

## 6. Highlighting Results -- ts_headline

`ts_headline` returns a text excerpt with search terms highlighted. It operates
on the **original text**, not the tsvector, so it is slower than ranking.

```sql
ts_headline([ config regconfig, ] document text, query tsquery [, options text ])
```

### Options

| Option | Default | Description |
|--------|---------|-------------|
| `StartSel` | `<b>` | Opening highlight tag |
| `StopSel` | `</b>` | Closing highlight tag |
| `MaxWords` | `35` | Maximum words in headline |
| `MinWords` | `15` | Minimum words in headline |
| `MaxFragments` | `0` | Number of fragments (0 = single excerpt) |
| `FragmentDelimiter` | ` ... ` | Separator between fragments |
| `HighlightAll` | `false` | Show entire document highlighted |

```sql
SELECT
    name,
    ts_headline(
        'english',
        name || ' ' || array_to_string(tags, ' '),
        to_tsquery('english', 'laptop'),
        'StartSel=<<, StopSel=>>, MaxWords=10, MinWords=5'
    ) AS headline
FROM products
WHERE search_vec @@ to_tsquery('english', 'laptop');
```

**Performance warning:** `ts_headline` re-parses the original text for every
row. Use it only on the **final result set** (after filtering and LIMIT), not
on every row in the table.

---

## 7. Indexing Full-Text Search

Without an index, every full-text query must call `to_tsvector` on every row --
far too slow for production.

### Approach 1: Stored tsvector column + GIN index

This is the approach our sample database uses:

```sql
-- 1. Add a tsvector column
ALTER TABLE products ADD COLUMN search_vec TSVECTOR;

-- 2. Populate it
UPDATE products
SET search_vec = to_tsvector('english',
    name || ' ' || coalesce(array_to_string(tags, ' '), ''));

-- 3. Create GIN index
CREATE INDEX idx_products_search ON products USING GIN(search_vec);

-- 4. Query against the stored column (fast!)
SELECT name FROM products WHERE search_vec @@ to_tsquery('english', 'laptop');
```

**Advantage:** fastest queries, no re-parsing at query time.
**Disadvantage:** you must keep the column in sync (trigger or generated column).

### Approach 2: Generated column (PostgreSQL 12+)

```sql
ALTER TABLE example ADD COLUMN search_vec TSVECTOR
    GENERATED ALWAYS AS (
        to_tsvector('english', coalesce(title, '') || ' ' || coalesce(body, ''))
    ) STORED;

CREATE INDEX idx_example_search ON example USING GIN(search_vec);
```

Automatically stays in sync with source columns.

### Approach 3: Expression index (no extra column)

```sql
-- Must use 2-argument form with explicit config
CREATE INDEX idx_body_search ON articles
    USING GIN(to_tsvector('english', body));

-- Query MUST match the index expression exactly
SELECT * FROM articles
WHERE to_tsvector('english', body) @@ to_tsquery('english', 'term');
```

**Advantage:** no extra column.
**Disadvantage:** slightly slower reads (must verify with `to_tsvector` call).

### GIN vs GiST for full-text search

| Feature | GIN | GiST |
|---------|-----|------|
| Build speed | Slower | Faster |
| Query speed | Faster | Slower |
| Update speed | Slower (but `fastupdate` helps) | Faster |
| Index size | Larger | Smaller |
| **Recommended for** | **Most FTS use cases** | Rarely updated, space-constrained |

> **Reference:** <https://www.postgresql.org/docs/18/textsearch-indexes.html>

---

## 8. Combining Full-Text Search with pg_trgm

The `pg_trgm` extension (already enabled in our database) provides trigram-based
similarity search -- useful for **fuzzy matching** and **typo tolerance**, which
standard FTS does not offer.

```sql
-- Trigram similarity (0 = no similarity, 1 = identical)
SELECT similarity('laptop', 'lapto');   -- ~0.5
SELECT similarity('laptop', 'laptop');  -- 1.0

-- Fuzzy search with trigram index
CREATE INDEX idx_products_name_trgm ON products
    USING GIN(name gin_trgm_ops);

-- Find products with names similar to a misspelled term
SELECT name, similarity(name, 'laptp') AS sim
FROM products
WHERE name % 'laptp'          -- % is the similarity operator
ORDER BY sim DESC;
```

Use FTS for **meaning-based search** (stemming, stop words, ranking).
Use `pg_trgm` for **spelling-based search** (typos, autocomplete).

---

## 9. Practical Pattern: Building a Search Feature

Putting it all together -- a typical product search:

```sql
WITH query AS (
    SELECT websearch_to_tsquery('english', 'business laptop lightweight') AS q
)
SELECT
    p.name,
    p.price,
    ts_rank_cd(p.search_vec, q.q) AS rank,
    ts_headline('english',
        p.name || ' ' || array_to_string(p.tags, ' '),
        q.q,
        'StartSel=**, StopSel=**, MaxWords=15'
    ) AS headline
FROM products p, query q
WHERE p.search_vec @@ q.q
ORDER BY rank DESC;
```

---

## Summary

| Concept | Purpose |
|---------|---------|
| `tsvector` | Stores normalised, position-aware lexemes |
| `tsquery` | Stores boolean search query |
| `@@` | Match operator |
| `to_tsvector(config, text)` | Normalise text into tsvector |
| `to_tsquery` / `plainto_tsquery` / `phraseto_tsquery` / `websearch_to_tsquery` | Create tsquery from text |
| `setweight(vec, 'A')` | Assign weight to lexemes |
| `ts_rank` / `ts_rank_cd` | Score relevance |
| `ts_headline` | Highlight matching text |
| GIN index | Fast full-text lookups |
| `pg_trgm` | Fuzzy/typo-tolerant matching |

---

## Further Reading

- [PostgreSQL 18 -- Full Text Search](https://www.postgresql.org/docs/18/textsearch.html)
- [PostgreSQL 18 -- Text Search Types](https://www.postgresql.org/docs/18/datatype-textsearch.html)
- [PostgreSQL 18 -- Text Search Functions and Operators](https://www.postgresql.org/docs/18/functions-textsearch.html)
- [PostgreSQL 18 -- Preferred Index Types for Text Search](https://www.postgresql.org/docs/18/textsearch-indexes.html)
- [PostgreSQL 18 -- pg_trgm Extension](https://www.postgresql.org/docs/18/pgtrgm.html)
