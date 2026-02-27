-- =============================================================
-- Sample dataset for the Advanced PostgreSQL Course
-- E-commerce domain: customers, products, orders, reviews, etc.
-- =============================================================

-- Enable useful extensions
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- -----------------------------------------------------------
-- SCHEMA
-- -----------------------------------------------------------

CREATE TABLE categories (
    id          SERIAL PRIMARY KEY,
    name        TEXT NOT NULL UNIQUE,
    parent_id   INT REFERENCES categories(id),
    created_at  TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE products (
    id          SERIAL PRIMARY KEY,
    name        TEXT NOT NULL,
    category_id INT REFERENCES categories(id),
    price       NUMERIC(10,2) NOT NULL CHECK (price > 0),
    stock       INT NOT NULL DEFAULT 0,
    tags        TEXT[] DEFAULT '{}',
    metadata    JSONB DEFAULT '{}',
    search_vec  TSVECTOR,
    created_at  TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE customers (
    id          SERIAL PRIMARY KEY,
    first_name  TEXT NOT NULL,
    last_name   TEXT NOT NULL,
    email       TEXT NOT NULL UNIQUE,
    address     JSONB DEFAULT '{}',
    created_at  TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE orders (
    id           SERIAL PRIMARY KEY,
    customer_id  INT NOT NULL REFERENCES customers(id),
    status       TEXT NOT NULL DEFAULT 'pending'
                    CHECK (status IN ('pending','processing','shipped','delivered','cancelled')),
    total        NUMERIC(12,2) NOT NULL DEFAULT 0,
    placed_at    TIMESTAMPTZ DEFAULT now(),
    shipped_at   TIMESTAMPTZ,
    delivered_at TIMESTAMPTZ
);

CREATE TABLE order_items (
    id          SERIAL PRIMARY KEY,
    order_id    INT NOT NULL REFERENCES orders(id),
    product_id  INT NOT NULL REFERENCES products(id),
    quantity    INT NOT NULL CHECK (quantity > 0),
    unit_price  NUMERIC(10,2) NOT NULL
);

CREATE TABLE reviews (
    id          SERIAL PRIMARY KEY,
    product_id  INT NOT NULL REFERENCES products(id),
    customer_id INT NOT NULL REFERENCES customers(id),
    rating      INT NOT NULL CHECK (rating BETWEEN 1 AND 5),
    title       TEXT,
    body        TEXT,
    created_at  TIMESTAMPTZ DEFAULT now()
);

-- Employees with hierarchy (for recursive CTE exercises)
CREATE TABLE employees (
    id          SERIAL PRIMARY KEY,
    name        TEXT NOT NULL,
    title       TEXT NOT NULL,
    manager_id  INT REFERENCES employees(id),
    department  TEXT NOT NULL,
    salary      NUMERIC(10,2) NOT NULL,
    hired_at    DATE NOT NULL
);

-- Audit log (for trigger exercises)
CREATE TABLE audit_log (
    id          SERIAL PRIMARY KEY,
    table_name  TEXT NOT NULL,
    operation   TEXT NOT NULL,
    row_id      INT,
    old_data    JSONB,
    new_data    JSONB,
    changed_at  TIMESTAMPTZ DEFAULT now(),
    changed_by  TEXT DEFAULT current_user
);

-- -----------------------------------------------------------
-- SEED DATA
-- -----------------------------------------------------------

-- Categories (hierarchical)
INSERT INTO categories (id, name, parent_id) VALUES
    (1,  'Electronics',    NULL),
    (2,  'Laptops',        1),
    (3,  'Smartphones',    1),
    (4,  'Accessories',    1),
    (5,  'Clothing',       NULL),
    (6,  'Men',            5),
    (7,  'Women',          5),
    (8,  'Books',          NULL),
    (9,  'Fiction',        8),
    (10, 'Non-Fiction',    8),
    (11, 'Programming',    10),
    (12, 'Home & Garden',  NULL),
    (13, 'Kitchen',        12),
    (14, 'Furniture',      12);

SELECT setval('categories_id_seq', 14);

-- Products
INSERT INTO products (name, category_id, price, stock, tags, metadata) VALUES
    ('ThinkPad X1 Carbon',      2,  1299.99, 45,  '{laptop,business,ultrabook}',
        '{"brand":"Lenovo","cpu":"i7-1365U","ram":"16GB","storage":"512GB SSD","weight_kg":1.12}'),
    ('MacBook Pro 16"',         2,  2499.99, 30,  '{laptop,creative,premium}',
        '{"brand":"Apple","cpu":"M3 Pro","ram":"18GB","storage":"512GB SSD","weight_kg":2.14}'),
    ('Galaxy S24 Ultra',        3,  1199.99, 80,  '{phone,android,flagship}',
        '{"brand":"Samsung","screen":"6.8 inch","battery":"5000mAh","camera":"200MP"}'),
    ('iPhone 15 Pro',           3,  999.99,  120, '{phone,ios,flagship}',
        '{"brand":"Apple","screen":"6.1 inch","battery":"3274mAh","camera":"48MP"}'),
    ('USB-C Hub 7-in-1',       4,  49.99,   200, '{accessory,usb,hub}',
        '{"brand":"Anker","ports":["HDMI","USB-A x2","USB-C","SD","microSD","ethernet"]}'),
    ('Wireless Mouse MX',      4,  79.99,   150, '{accessory,mouse,wireless}',
        '{"brand":"Logitech","dpi":4000,"battery_life":"70 days","connectivity":"Bluetooth"}'),
    ('Noise Cancelling XM5',   4,  349.99,  60,  '{accessory,headphones,audio}',
        '{"brand":"Sony","type":"over-ear","anc":true,"battery_hours":30}'),
    ('Classic Denim Jacket',   6,  89.99,   100, '{jacket,denim,casual}',
        '{"material":"cotton","sizes":["S","M","L","XL"]}'),
    ('Slim Fit Chinos',        6,  59.99,   180, '{pants,chinos,business-casual}',
        '{"material":"cotton-stretch","sizes":["28","30","32","34","36"]}'),
    ('Summer Floral Dress',    7,  74.99,   90,  '{dress,summer,floral}',
        '{"material":"polyester","sizes":["XS","S","M","L"]}'),
    ('Wool Blend Coat',        7,  199.99,  40,  '{coat,winter,wool}',
        '{"material":"wool-blend","sizes":["S","M","L"]}'),
    ('Clean Code',             11, 39.99,   300, '{book,programming,best-practices}',
        '{"author":"Robert C. Martin","pages":464,"isbn":"978-0132350884","year":2008}'),
    ('Designing Data Apps',    11, 44.99,   250, '{book,programming,distributed-systems}',
        '{"author":"Martin Kleppmann","pages":616,"isbn":"978-1449373320","year":2017}'),
    ('The Pragmatic Programmer', 11, 49.99, 200, '{book,programming,career}',
        '{"author":"David Thomas, Andrew Hunt","pages":352,"isbn":"978-0135957059","year":2019}'),
    ('Dune',                   9,  14.99,   500, '{book,fiction,sci-fi}',
        '{"author":"Frank Herbert","pages":688,"isbn":"978-0441172719","year":1965}'),
    ('Project Hail Mary',      9,  16.99,   400, '{book,fiction,sci-fi}',
        '{"author":"Andy Weir","pages":496,"isbn":"978-0593135204","year":2021}'),
    ('Cast Iron Skillet 12"',  13, 34.99,   150, '{kitchen,cookware,cast-iron}',
        '{"brand":"Lodge","diameter_inches":12,"weight_kg":3.6,"seasoned":true}'),
    ('Chef Knife 8"',          13, 129.99,  70,  '{kitchen,knife,professional}',
        '{"brand":"Wüsthof","blade_length_cm":20,"material":"stainless steel","origin":"Germany"}'),
    ('Standing Desk',          14, 599.99,  25,  '{furniture,desk,ergonomic}',
        '{"brand":"Uplift","height_range":"25-51 inches","motor":"dual","weight_capacity_kg":145}'),
    ('Ergonomic Chair',        14, 449.99,  35,  '{furniture,chair,ergonomic}',
        '{"brand":"Herman Miller","model":"Aeron","adjustable":true,"lumbar_support":true}');

-- Update search vector for full-text search
UPDATE products SET search_vec = to_tsvector('english', name || ' ' || coalesce(array_to_string(tags, ' '), ''));

CREATE INDEX idx_products_search ON products USING GIN(search_vec);
CREATE INDEX idx_products_tags ON products USING GIN(tags);
CREATE INDEX idx_products_metadata ON products USING GIN(metadata jsonb_path_ops);

-- Customers
INSERT INTO customers (first_name, last_name, email, address) VALUES
    ('Alice',   'Johnson',  'alice@example.com',    '{"street":"123 Oak St","city":"Portland","state":"OR","zip":"97201","country":"US"}'),
    ('Bob',     'Smith',    'bob@example.com',      '{"street":"456 Pine Ave","city":"Seattle","state":"WA","zip":"98101","country":"US"}'),
    ('Carol',   'Williams', 'carol@example.com',    '{"street":"789 Elm Blvd","city":"Austin","state":"TX","zip":"73301","country":"US"}'),
    ('David',   'Brown',    'david@example.com',    '{"street":"321 Maple Dr","city":"Denver","state":"CO","zip":"80201","country":"US"}'),
    ('Eve',     'Davis',    'eve@example.com',      '{"street":"654 Cedar Ln","city":"Chicago","state":"IL","zip":"60601","country":"US"}'),
    ('Frank',   'Miller',   'frank@example.com',    '{"street":"987 Birch Rd","city":"Boston","state":"MA","zip":"02101","country":"US"}'),
    ('Grace',   'Wilson',   'grace@example.com',    '{"street":"147 Walnut St","city":"Miami","state":"FL","zip":"33101","country":"US"}'),
    ('Henry',   'Moore',    'henry@example.com',    '{"street":"258 Spruce Ave","city":"Phoenix","state":"AZ","zip":"85001","country":"US"}'),
    ('Ivy',     'Taylor',   'ivy@example.com',      '{"street":"369 Ash Ct","city":"Nashville","state":"TN","zip":"37201","country":"US"}'),
    ('Jack',    'Anderson', 'jack@example.com',     '{"street":"480 Poplar Way","city":"San Francisco","state":"CA","zip":"94101","country":"US"}'),
    ('Karen',   'Thomas',   'karen@example.com',    '{"street":"591 Willow Pl","city":"New York","state":"NY","zip":"10001","country":"US"}'),
    ('Leo',     'Jackson',  'leo@example.com',      '{"street":"702 Juniper St","city":"Minneapolis","state":"MN","zip":"55401","country":"US"}');

-- Orders (spread across different dates and statuses)
INSERT INTO orders (customer_id, status, total, placed_at, shipped_at, delivered_at) VALUES
    (1,  'delivered',  1349.98, '2024-01-15 10:30:00+00', '2024-01-17 08:00:00+00', '2024-01-20 14:00:00+00'),
    (1,  'delivered',  94.98,   '2024-03-10 14:20:00+00', '2024-03-12 09:00:00+00', '2024-03-15 11:00:00+00'),
    (2,  'delivered',  2549.98, '2024-02-05 09:15:00+00', '2024-02-07 10:00:00+00', '2024-02-11 16:00:00+00'),
    (2,  'shipped',    129.99,  '2024-06-20 16:45:00+00', '2024-06-22 07:00:00+00', NULL),
    (3,  'delivered',  1259.98, '2024-01-20 11:00:00+00', '2024-01-22 08:30:00+00', '2024-01-25 13:00:00+00'),
    (3,  'processing', 599.99,  '2024-07-01 08:30:00+00', NULL, NULL),
    (4,  'delivered',  449.99,  '2024-03-15 13:00:00+00', '2024-03-17 09:00:00+00', '2024-03-20 15:00:00+00'),
    (4,  'delivered',  54.98,   '2024-05-10 17:30:00+00', '2024-05-12 08:00:00+00', '2024-05-15 12:00:00+00'),
    (5,  'delivered',  1199.99, '2024-02-14 12:00:00+00', '2024-02-16 07:30:00+00', '2024-02-19 14:00:00+00'),
    (5,  'cancelled',  349.99,  '2024-04-01 10:00:00+00', NULL, NULL),
    (6,  'delivered',  999.99,  '2024-04-20 15:00:00+00', '2024-04-22 09:00:00+00', '2024-04-26 11:00:00+00'),
    (6,  'pending',    164.98,  '2024-07-05 09:00:00+00', NULL, NULL),
    (7,  'delivered',  1349.98, '2024-03-01 10:45:00+00', '2024-03-03 08:00:00+00', '2024-03-06 14:00:00+00'),
    (7,  'delivered',  89.99,   '2024-05-25 14:30:00+00', '2024-05-27 07:00:00+00', '2024-05-30 13:00:00+00'),
    (8,  'delivered',  2499.99, '2024-01-05 08:00:00+00', '2024-01-07 09:00:00+00', '2024-01-10 15:00:00+00'),
    (8,  'shipped',    74.99,   '2024-06-15 11:30:00+00', '2024-06-17 08:00:00+00', NULL),
    (9,  'delivered',  629.98,  '2024-02-28 13:00:00+00', '2024-03-02 08:00:00+00', '2024-03-05 12:00:00+00'),
    (9,  'processing', 349.99,  '2024-07-03 10:00:00+00', NULL, NULL),
    (10, 'delivered',  1049.98, '2024-04-10 09:30:00+00', '2024-04-12 07:00:00+00', '2024-04-15 14:00:00+00'),
    (10, 'delivered',  84.98,   '2024-06-01 16:00:00+00', '2024-06-03 08:00:00+00', '2024-06-06 11:00:00+00'),
    (11, 'delivered',  199.99,  '2024-05-05 12:00:00+00', '2024-05-07 09:00:00+00', '2024-05-10 13:00:00+00'),
    (11, 'pending',    1299.99, '2024-07-06 14:00:00+00', NULL, NULL),
    (12, 'delivered',  479.98,  '2024-03-20 10:00:00+00', '2024-03-22 08:00:00+00', '2024-03-25 14:00:00+00'),
    (12, 'delivered',  59.99,   '2024-06-10 15:00:00+00', '2024-06-12 07:30:00+00', '2024-06-15 12:00:00+00'),
    (1,  'processing', 449.99,  '2024-07-02 11:00:00+00', NULL, NULL),
    (3,  'delivered',  134.98,  '2024-04-05 08:45:00+00', '2024-04-07 09:00:00+00', '2024-04-10 13:00:00+00'),
    (5,  'delivered',  79.99,   '2024-05-20 10:30:00+00', '2024-05-22 08:00:00+00', '2024-05-25 14:00:00+00'),
    (7,  'pending',    44.99,   '2024-07-07 09:00:00+00', NULL, NULL),
    (9,  'delivered',  1199.99, '2024-01-25 14:00:00+00', '2024-01-27 08:00:00+00', '2024-01-30 15:00:00+00'),
    (11, 'delivered',  129.99,  '2024-06-05 13:00:00+00', '2024-06-07 07:00:00+00', '2024-06-10 12:00:00+00');

-- Order Items
INSERT INTO order_items (order_id, product_id, quantity, unit_price) VALUES
    (1,  1,  1, 1299.99), (1,  5,  1, 49.99),
    (2,  9,  1, 59.99),   (2,  17, 1, 34.99),
    (3,  2,  1, 2499.99), (3,  5,  1, 49.99),
    (4,  18, 1, 129.99),
    (5,  3,  1, 1199.99), (5,  9,  1, 59.99),
    (6,  19, 1, 599.99),
    (7,  20, 1, 449.99),
    (8,  12, 1, 39.99),   (8,  15, 1, 14.99),
    (9,  3,  1, 1199.99),
    (10, 7,  1, 349.99),
    (11, 4,  1, 999.99),
    (12, 18, 1, 129.99),  (12, 17, 1, 34.99),
    (13, 1,  1, 1299.99), (13, 5,  1, 49.99),
    (14, 8,  1, 89.99),
    (15, 2,  1, 2499.99),
    (16, 10, 1, 74.99),
    (17, 19, 1, 599.99),  (17, 6,  1, 29.99),
    (18, 7,  1, 349.99),
    (19, 4,  1, 999.99),  (19, 5,  1, 49.99),
    (20, 12, 1, 39.99),   (20, 13, 1, 44.99),
    (21, 11, 1, 199.99),
    (22, 1,  1, 1299.99),
    (23, 20, 1, 449.99),  (23, 6,  1, 29.99),
    (24, 9,  1, 59.99),
    (25, 20, 1, 449.99),
    (26, 12, 1, 39.99),   (26, 14, 1, 49.99),  (26, 16, 1, 16.99),  (26, 15, 1, 14.99),
    (27, 6,  1, 79.99),
    (28, 13, 1, 44.99),
    (29, 3,  1, 1199.99),
    (30, 18, 1, 129.99);

-- Reviews
INSERT INTO reviews (product_id, customer_id, rating, title, body, created_at) VALUES
    (1,  1,  5, 'Best business laptop',     'Lightweight, fast, and the keyboard is amazing.',                 '2024-02-01 10:00:00+00'),
    (1,  7,  4, 'Great but pricey',          'Excellent build quality. Wish it had a better GPU.',             '2024-03-15 14:00:00+00'),
    (2,  8,  5, 'M3 Pro is a beast',         'Compiles my projects in seconds. Battery lasts all day.',        '2024-01-20 09:00:00+00'),
    (2,  3,  4, 'Almost perfect',            'Great machine but heavy for travel.',                            '2024-02-10 11:00:00+00'),
    (3,  5,  5, 'Camera is incredible',      'The 200MP sensor takes stunning photos even in low light.',      '2024-03-01 08:00:00+00'),
    (3,  9,  4, 'Big phone, big features',   'Love the S Pen integration. A bit too large for one hand.',      '2024-02-15 16:00:00+00'),
    (4,  6,  5, 'Smooth iOS experience',     'Best phone I have ever owned. Face ID is flawless.',             '2024-05-10 10:00:00+00'),
    (4,  10, 4, 'Great but predictable',     'Solid upgrade from the 14 Pro. Nothing groundbreaking though.',  '2024-05-20 13:00:00+00'),
    (5,  1,  4, 'Essential travel companion','All the ports I need. Slightly warm under heavy use.',           '2024-02-05 12:00:00+00'),
    (5,  3,  5, 'Perfect hub',              'Ethernet port is a lifesaver in hotels.',                         '2024-02-15 09:00:00+00'),
    (7,  9,  5, 'Silence is golden',         'Best noise cancellation on the market. Period.',                 '2024-03-10 15:00:00+00'),
    (7,  5,  3, 'Good but uncomfortable',    'ANC is great but they hurt my ears after 2 hours.',             '2024-04-20 11:00:00+00'),
    (12, 4,  5, 'Changed how I write code',  'Every developer should read this book at least once.',          '2024-04-01 08:00:00+00'),
    (12, 8,  4, 'Solid principles',          'Some examples feel dated but the concepts are timeless.',        '2024-05-15 14:00:00+00'),
    (13, 10, 5, 'Must read for backend devs','The best book on distributed systems for practitioners.',        '2024-05-01 09:00:00+00'),
    (14, 12, 4, 'Practical wisdom',          'Great tips but some overlap with Clean Code.',                   '2024-06-10 10:00:00+00'),
    (15, 9,  5, 'A masterpiece',             'The world-building is unparalleled. A must-read classic.',       '2024-02-20 16:00:00+00'),
    (16, 1,  5, 'Could not put it down',     'Andy Weir does it again. Funny, smart, and emotional.',          '2024-03-25 11:00:00+00'),
    (17, 2,  5, 'Lifetime purchase',         'This skillet will outlast me. Perfect sear every time.',         '2024-04-10 08:00:00+00'),
    (18, 4,  5, 'Worth every penny',         'Precision cutting. Changed my cooking experience.',              '2024-04-15 14:00:00+00'),
    (19, 6,  4, 'Great desk, slow delivery', 'The desk itself is fantastic. Took 3 weeks to arrive.',         '2024-05-05 10:00:00+00'),
    (19, 9,  5, 'Best WFH investment',       'My back thanks me every day. Smooth height adjustment.',        '2024-03-15 09:00:00+00'),
    (20, 7,  5, 'The Aeron lives up to hype','Expensive but my posture has never been better.',                '2024-04-01 13:00:00+00'),
    (20, 10, 4, 'Comfortable but runs hot',  'Great chair. Mesh seat can get warm in summer.',                 '2024-05-10 15:00:00+00'),
    (6,  12, 4, 'Smooth and precise',        'Great mouse for productivity. Scroll wheel is addictive.',      '2024-04-05 10:00:00+00'),
    (8,  7,  4, 'Classic staple',            'Good quality denim. Runs slightly large.',                       '2024-06-01 09:00:00+00'),
    (10, 8,  5, 'Perfect summer dress',      'Beautiful print and very comfortable.',                          '2024-06-20 11:00:00+00'),
    (11, 11, 5, 'Warm and elegant',          'Perfect for winter. Gets compliments everywhere.',               '2024-05-15 14:00:00+00');

-- Employees (organizational hierarchy)
INSERT INTO employees (id, name, title, manager_id, department, salary, hired_at) VALUES
    (1,  'Sarah Chen',       'CEO',                    NULL, 'Executive',   250000, '2015-01-10'),
    (2,  'Mike Rodriguez',   'CTO',                    1,    'Engineering', 200000, '2015-03-15'),
    (3,  'Lisa Park',        'CFO',                    1,    'Finance',     195000, '2015-06-01'),
    (4,  'James Wilson',     'VP Engineering',          2,    'Engineering', 175000, '2016-02-20'),
    (5,  'Anna Kowalski',    'VP Product',              2,    'Product',     170000, '2016-05-10'),
    (6,  'Tom Harris',       'Finance Director',        3,    'Finance',     140000, '2017-01-15'),
    (7,  'Emily Zhang',      'Senior Backend Engineer', 4,    'Engineering', 145000, '2018-03-01'),
    (8,  'Ryan O''Brien',    'Senior Frontend Engineer',4,    'Engineering', 140000, '2018-06-15'),
    (9,  'Sofia Martinez',   'Backend Engineer',        7,    'Engineering', 120000, '2020-01-10'),
    (10, 'Chris Lee',        'Backend Engineer',        7,    'Engineering', 115000, '2020-09-01'),
    (11, 'Diana Patel',      'Frontend Engineer',       8,    'Engineering', 118000, '2021-02-15'),
    (12, 'Alex Turner',      'Junior Engineer',         9,    'Engineering', 85000,  '2023-06-01'),
    (13, 'Mia Johnson',      'Product Manager',         5,    'Product',     130000, '2019-04-20'),
    (14, 'Noah Kim',         'Product Designer',        5,    'Product',     125000, '2019-08-10'),
    (15, 'Olivia Brown',     'Accountant',              6,    'Finance',     95000,  '2020-03-15'),
    (16, 'Liam Davis',       'Financial Analyst',       6,    'Finance',     100000, '2021-07-01');

SELECT setval('employees_id_seq', 16);

-- -----------------------------------------------------------
-- HELPER VIEWS (used in some exercises)
-- -----------------------------------------------------------

CREATE VIEW order_summary AS
SELECT
    o.id AS order_id,
    c.first_name || ' ' || c.last_name AS customer_name,
    c.email,
    o.status,
    o.total,
    o.placed_at,
    COUNT(oi.id) AS item_count
FROM orders o
JOIN customers c ON c.id = o.customer_id
JOIN order_items oi ON oi.order_id = o.id
GROUP BY o.id, c.first_name, c.last_name, c.email, o.status, o.total, o.placed_at;
