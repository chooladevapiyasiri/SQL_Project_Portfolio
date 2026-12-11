/* ============================================================================
 * Script Purpose: Models Instacart grocery order tables, validates and stages
 *                 order/product datasets, runs basket-size, reorder-streak,
 *                 market-basket lift, RFM, and cadence analyses, and builds
 *                 Tableau/BI reporting tables and views.
 * Author & Date:  Chooladeva Piyasiri | Updated: December 11, 2026
 * Dependencies: Raw Instacart Kaggle CSVs (departments, aisles, products,
 *                 orders, order_products_prior, order_products_train) loaded
 *                 into the database.
 * SQL Dialect:    Microsoft SQL Server (T-SQL)
 * ============================================================================ */

-- ============================================================================
-- SECTION 1: DATABASE SCHEMA, CONSTRAINTS & INDEXES
-- ============================================================================

-- Drop existing views and tables in dependency order to allow the script
-- to be executed again without object conflicts.
DROP VIEW IF EXISTS dbo.dim_products;
DROP VIEW IF EXISTS dbo.order_products_all;
DROP TABLE IF EXISTS dbo.mv_time_to_reorder;
DROP TABLE IF EXISTS dbo.mv_customer_segmentation;
DROP TABLE IF EXISTS dbo.mv_department_pair_rankings;
DROP TABLE IF EXISTS dbo.mv_product_pair_lift;
DROP TABLE IF EXISTS dbo.mv_habit_vs_trial;
DROP TABLE IF EXISTS dbo.mv_reorder_rate_by_aisle;
DROP TABLE IF EXISTS dbo.mv_reorder_rate_by_product;
DROP TABLE IF EXISTS dbo.mv_streak_summary_by_product;
DROP TABLE IF EXISTS dbo.mv_basket_trend_dow_hour;
DROP TABLE IF EXISTS dbo.mv_basket_size_distribution;
DROP TABLE IF EXISTS dbo.mv_basket_size_stats;
DROP TABLE IF EXISTS dbo.order_products_all_tbl;
DROP TABLE IF EXISTS dbo.order_products_train;
DROP TABLE IF EXISTS dbo.order_products_prior;
DROP TABLE IF EXISTS dbo.orders;
DROP TABLE IF EXISTS dbo.products;
DROP TABLE IF EXISTS dbo.aisles;
DROP TABLE IF EXISTS dbo.departments;
GO

IF DB_ID(N'InstacartMarketBasketDW') IS NULL
BEGIN
    CREATE Database InstacartMarketBasketDW;
END
GO

USE InstacartMarketBasketDW;
GO

CREATE TABLE departments (
    department_id INT PRIMARY KEY,
    department VARCHAR(100)
);

CREATE TABLE aisles (
    aisle_id INT PRIMARY KEY,
    aisle VARCHAR(150)
);

CREATE TABLE products (
    product_id INT PRIMARY KEY,
    product_name VARCHAR(300),
    aisle_id INT REFERENCES aisles(aisle_id),
    department_id INT REFERENCES departments(department_id)
);
 
CREATE TABLE orders (
    order_id INT PRIMARY KEY,
    user_id INT,
    eval_set VARCHAR(10),
    order_number INT,
    order_dow SMALLINT,
    order_hour_of_day SMALLINT,
    days_since_prior_order NUMERIC(4,1) NULL
);
 
CREATE TABLE order_products_prior (
    order_id INT REFERENCES orders(order_id),
    product_id INT REFERENCES products(product_id),
    add_to_cart_order INT,
    reordered SMALLINT
);

CREATE TABLE order_products_train (
    order_id INT REFERENCES orders(order_id),
    product_id INT REFERENCES products(product_id),
    add_to_cart_order INT,
    reordered SMALLINT
);

CREATE INDEX idx_orders_user_id            ON orders(user_id);
CREATE INDEX idx_op_prior_order_id         ON order_products_prior(order_id);
CREATE INDEX idx_op_prior_product_id       ON order_products_prior(product_id);
CREATE INDEX idx_op_train_order_id         ON order_products_train(order_id);
CREATE INDEX idx_products_aisle_dept       ON products(aisle_id, department_id);

-- ============================================================================
-- SECTION 2: VALIDATION, DEDUPLICATION & MATERIALIZATION
-- ============================================================================

-- Row count in prior and train order-product tables before unioning
-- Note: Establishes baseline row counts across prior and train tables before cleaning and materialization
SELECT
    COUNT(*) AS prior_rows_before,
    (SELECT COUNT(*) FROM dbo.order_products_train) AS train_rows_before,
    COUNT(*) + (SELECT COUNT(*) FROM dbo.order_products_train) AS combined_rows_before
FROM dbo.order_products_prior AS opp;
GO

-- Order_products_prior holds each user's full order history EXCEPT their
-- single most recent order. order_products_train holds just that most-recent 
-- order, for a subset of users (the rest are withheld in the 'test' eval_set,
-- which has no product data at all and isn't usable here). For this analysis,
-- a complete order history is created by combining prior and available training-set 
-- order records into a single view.
-- Note: Uses UNION ALL to append both datasets while retaining all records.
CREATE VIEW order_products_all AS
    SELECT order_id, product_id, add_to_cart_order, reordered
    FROM order_products_prior
    UNION ALL
    SELECT order_id, product_id, add_to_cart_order, reordered
    FROM order_products_train;

-- ============================================================================
-- SECTION 3: BASKET SIZE, STREAKS, LIFT, RFM & CADENCE
-- ============================================================================

-- Calculate average, median, minimum, maximum and standard deviation of basket sizes.
-- Note: Uses PERCENTILE_CONT for exact median and CROSS JOIN to combine scalar summary stats with median.
WITH basket_sizes AS (
    SELECT order_id, COUNT(*) AS items_in_order
    FROM order_products_all
    GROUP BY order_id
),
stats AS (
    SELECT
        ROUND(AVG(items_in_order), 2) AS avg_basket_size,
        MIN(items_in_order) AS min_basket_size,
        MAX(items_in_order) AS max_basket_size,
        STDEV(items_in_order) AS stddev_basket_size
    FROM basket_sizes
),
median AS ( 
    SELECT DISTINCT
        PERCENTILE_CONT(0.5)
            WITHIN GROUP (ORDER BY items_in_order)
            OVER () AS median_basket_size
    FROM basket_sizes
)
SELECT
    s.avg_basket_size,
    m.median_basket_size,
    s.min_basket_size,
    s.max_basket_size,
    s.stddev_basket_size
FROM stats s
CROSS JOIN median m;

-- Full frequency distribution of orders by item count (basket size)
-- Note: Groups orders by exact item count to reveal typical vs. tail basket sizes.
WITH basket_sizes AS (
    SELECT order_id, COUNT(*) AS items_in_order
    FROM order_products_all
    GROUP BY order_id
)
SELECT items_in_order, COUNT(*) AS num_orders
FROM basket_sizes
GROUP BY items_in_order
ORDER BY items_in_order;

-- Analyse average basket size by day of the week and hour of the day.
-- Note: Uses grouped hourly averages and a window function to calculate
--       the average of hourly basket sizes within each day of the week.
WITH basket_sizes AS (
    SELECT o.order_id, o.order_dow, o.order_hour_of_day,
           COUNT(op.product_id) AS items_in_order
    FROM orders o
    JOIN order_products_all op 
        ON op.order_id = o.order_id
    GROUP BY o.order_id, o.order_dow, o.order_hour_of_day
)
SELECT
    order_dow,
    order_hour_of_day,
    COUNT(*) AS num_orders,
    ROUND(AVG(items_in_order), 2) AS avg_basket_size,
    ROUND(AVG(AVG(items_in_order)) OVER (PARTITION BY order_dow), 2) AS avg_basket_size_for_dow
FROM basket_sizes
GROUP BY order_dow, order_hour_of_day
ORDER BY order_dow, order_hour_of_day;

-- Identify products with the longest consecutive reorder streaks and highest
-- average streak lengths across users.
-- Note: Reuses the gaps-and-islands approach to calculate user-product streaks,
--       then aggregates streak statistics at the product level.WITH user_product_orders AS (
 WITH user_product_orders AS (
     SELECT
        o.user_id,
        op.product_id,
        o.order_number,
        LAG(o.order_number) OVER (
            PARTITION BY o.user_id, op.product_id
            ORDER BY o.order_number
        ) AS prev_order_number
    FROM orders o
    JOIN order_products_all op
        ON op.order_id = o.order_id
),
streak_flags AS (
    SELECT
        user_id,
        product_id,
        order_number,
        CASE
            WHEN prev_order_number IS NOT NULL
                 AND order_number - prev_order_number = 1
            THEN 0   
            ELSE 1 
        END AS is_new_streak
    FROM user_product_orders
),
streak_groups AS (
    SELECT
        user_id,
        product_id,
        order_number,
        SUM(is_new_streak) OVER (
            PARTITION BY user_id, product_id
            ORDER BY order_number
        ) AS streak_id
    FROM streak_flags
)
SELECT
    user_id,
    product_id,
    streak_id,
    COUNT(*) AS streak_length,
    MIN(order_number) AS streak_start_order,
    MAX(order_number) AS streak_end_order
FROM streak_groups
GROUP BY user_id, product_id, streak_id
ORDER BY streak_length DESC;

-- Products with longest consecutive reorder streaks and highest average streak lengths across users
-- Note: Aggregates user-product streak islands up to the product level and joins dim/product metadata.
WITH user_product_orders AS (
    SELECT
        o.user_id,
        op.product_id,
        o.order_number,
        LAG(o.order_number) OVER (
            PARTITION BY o.user_id, op.product_id
            ORDER BY o.order_number
        ) AS prev_order_number
    FROM orders o
    JOIN order_products_all op
        ON op.order_id = o.order_id
),
streak_flags AS (
    SELECT
        user_id,
        product_id,
        order_number,
        CASE
            WHEN prev_order_number IS NOT NULL
                 AND order_number - prev_order_number = 1
            THEN 0
            ELSE 1
        END AS is_new_streak
    FROM user_product_orders
),
streak_groups AS (
    SELECT
        user_id,
        product_id,
        order_number,
        SUM(is_new_streak) OVER (
            PARTITION BY user_id, product_id
            ORDER BY order_number
            ROWS UNBOUNDED PRECEDING
        ) AS streak_id
    FROM streak_flags
),
streak_summary AS (
    SELECT
        user_id,
        product_id,
        streak_id,
        COUNT(*) AS streak_length,
        MIN(order_number) AS streak_start_order,
        MAX(order_number) AS streak_end_order
    FROM streak_groups
    GROUP BY
        user_id,
        product_id,
        streak_id
)
SELECT
    ss.product_id,
    p.product_name,
    COUNT(*) AS total_streaks,
    ROUND(
        AVG(CAST(ss.streak_length AS DECIMAL(18,2))),
        2
    ) AS avg_streak_length,
    MAX(ss.streak_length) AS longest_streak,
    SUM(
        CASE
            WHEN ss.streak_length >= 2
            THEN 1
            ELSE 0
        END
    ) AS repeat_streaks
FROM streak_summary ss
JOIN products p
    ON p.product_id = ss.product_id
GROUP BY
    ss.product_id,
    p.product_name
ORDER BY longest_streak DESC;

-- Reorder rate for products with at least 50 total purchases
-- Note: Uses HAVING COUNT(*) >= 50 to filter out low-volume tail products with noisy reorder ratios.
SELECT
    p.product_id,
    p.product_name,
    COUNT(*) AS times_purchased,
    SUM(op.reordered) AS times_reordered,
    ROUND(
        CAST(SUM(op.reordered) AS DECIMAL(10,4))
        / COUNT(*), 4) AS reorder_rate
FROM order_products_all op
JOIN products p 
    ON p.product_id = op.product_id
GROUP BY p.product_id, p.product_name
HAVING COUNT(*) >= 50         
ORDER BY reorder_rate DESC;

-- Compare reorder rates across aisles within each department.
-- Note: Joins products, aisles, and departments to compare repeat-purchase propensity across store sections.
SELECT
    d.department,
    a.aisle,
    COUNT(*) AS times_purchased,
    ROUND(
        CAST(SUM(op.reordered) AS DECIMAL(18,4))
        / COUNT(*), 4) AS reorder_rate
FROM order_products_all op
JOIN products p 
    ON p.product_id = op.product_id
JOIN aisles a
    ON a.aisle_id = p.aisle_id
JOIN departments d
    ON d.department_id = p.department_id
GROUP BY d.department, a.aisle
ORDER BY reorder_rate DESC;

-- Classify products with at least 50 purchases into Habit (>=90%), Trial (<=10%), and Mixed reorder tiers
-- Note: Uses a CTE to compute reorder_rate once before applying business classification thresholds.
WITH product_reorder_stats AS (
    SELECT
        p.product_id,
        p.product_name,
        COUNT(*) AS times_purchased,
        ROUND(
        CAST(SUM(op.reordered) AS DECIMAL(10,4))
        / COUNT(*), 4) AS reorder_rate
    FROM order_products_all op
    JOIN products p 
        ON p.product_id = op.product_id
    GROUP BY p.product_id, p.product_name
    HAVING COUNT(*) >= 50
)
SELECT
    product_id,
    product_name,
    times_purchased,
    reorder_rate,
    CASE
        WHEN reorder_rate >= 0.90 THEN 'Habit product'
        WHEN reorder_rate <= 0.10 THEN 'Trial product'
        ELSE 'Mixed'
    END AS product_type
FROM product_reorder_stats
ORDER BY reorder_rate DESC;

-- Identify frequently co-purchased product pairs and calculate their support and lift.
-- Note: Excludes baskets containing more than 50 items and products appearing
--       in fewer than 500 orders. Uses a self-join with product_a < product_b
--       to avoid duplicate pairs and self-pairs. Retains pairs occurring
--       together in at least 100 orders.
SELECT 
    order_id,
    product_id,
    add_to_cart_order,
    reordered
INTO order_products_all_tbl
FROM order_products_all;

CREATE CLUSTERED INDEX IX_order_products_all_tbl
ON order_products_all_tbl(order_id, product_id);

WITH normal_orders AS (
    SELECT order_id
    FROM order_products_all_tbl
    GROUP BY order_id
    HAVING COUNT(*) <= 50
),
frequent_products AS (
    SELECT product_id
    FROM order_products_all_tbl t
    JOIN normal_orders n 
        ON n.order_id = t.order_id
    GROUP BY product_id
    HAVING COUNT(DISTINCT t.order_id) >= 500
),
filtered AS (
    SELECT 
        t.order_id,
        t.product_id
    FROM order_products_all_tbl t
    JOIN normal_orders n
        ON n.order_id = t.order_id
    WHERE t.product_id IN (SELECT product_id FROM frequent_products)
),
total_orders AS (
    SELECT COUNT(DISTINCT order_id) AS n 
    FROM filtered
),
product_order_counts AS (
    SELECT product_id, COUNT(DISTINCT order_id) AS order_count
    FROM filtered
    GROUP BY product_id
),
pair_counts AS (
    SELECT
        a.product_id AS product_a,
        b.product_id AS product_b,
        COUNT_BIG(*) AS pair_count
    FROM filtered  a
    JOIN filtered  b
        ON a.order_id = b.order_id
       AND a.product_id < b.product_id
    GROUP BY a.product_id, b.product_id
    HAVING COUNT_BIG(*) >= 100
)
SELECT
    pa.product_name AS product_a_name,
    pb.product_name AS product_b_name,
    poc_a.order_count AS product_a_count,
    poc_b.order_count AS product_b_count,
    pc.pair_count,
    ROUND(CAST(pc.pair_count AS DECIMAL(18,6)) / t.n, 6) AS support,
    ROUND(
        (CAST(pc.pair_count AS DECIMAL(18,6)) / t.n)
        / ((CAST(poc_a.order_count AS DECIMAL(18,6)) / t.n)
           * (CAST(poc_b.order_count AS DECIMAL(18,6)) / t.n))
    , 2) AS lift
FROM pair_counts pc
CROSS JOIN total_orders t
JOIN product_order_counts poc_a ON poc_a.product_id = pc.product_a
JOIN product_order_counts poc_b ON poc_b.product_id = pc.product_b
JOIN products pa ON pa.product_id = pc.product_a
JOIN products pb ON pb.product_id = pc.product_b
ORDER BY lift DESC;

-- Top 5 most co-purchased product pairs within each department
-- Note: Restricts pairs to products within the same department and uses DENSE_RANK() per department.
WITH normal_orders AS (
    SELECT order_id
    FROM order_products_all_tbl
    GROUP BY order_id
    HAVING COUNT(*) <= 50
),
filtered AS (
    SELECT t.order_id, t.product_id
    FROM order_products_all_tbl t
    JOIN normal_orders n ON n.order_id = t.order_id
),
pair_counts AS (
    SELECT
        a.product_id AS product_a,
        b.product_id AS product_b,
        p1.department_id,
        COUNT_BIG(*) AS pair_count
    FROM filtered a
    JOIN filtered b
        ON a.order_id = b.order_id
       AND a.product_id < b.product_id
    JOIN products p1
        ON p1.product_id = a.product_id
    JOIN products p2
        ON p2.product_id = b.product_id
       AND p2.department_id = p1.department_id
    GROUP BY
        a.product_id,
        b.product_id,
        p1.department_id
    HAVING COUNT_BIG(*) >= 25
),
ranked_pairs AS (
    SELECT
        d.department,
        pa.product_name AS product_a_name,
        pb.product_name AS product_b_name,
        pc.pair_count,
        DENSE_RANK() OVER (
            PARTITION BY pc.department_id
            ORDER BY pc.pair_count DESC
        ) AS rank_in_department
    FROM pair_counts pc
    JOIN departments d
        ON d.department_id = pc.department_id
    JOIN products pa
        ON pa.product_id = pc.product_a
    JOIN products pb
        ON pb.product_id = pc.product_b
)
SELECT
    department,
    rank_in_department,
    product_a_name,
    product_b_name,
    pair_count
FROM ranked_pairs
WHERE rank_in_department <= 5
ORDER BY department,rank_in_department, pair_count DESC;

-- Customer segmentation using a recency proxy, order frequency, and average basket size quartiles
-- Note: Uses latest order's days_since_prior_order as recency proxy, flags single-order customers,
--       and computes NTILE(4) quartiles across recency, frequency, and basket size.
WITH user_orders AS (
    SELECT
        user_id,
        order_id,
        order_number,
        days_since_prior_order
    FROM orders
),
recency AS (
    SELECT
        user_id,
        days_since_prior_order AS recency_days
    FROM (
        SELECT
            user_id,
            days_since_prior_order,
            ROW_NUMBER() OVER (
                PARTITION BY user_id
                ORDER BY order_number DESC
            ) AS rn
        FROM user_orders
    ) x
    WHERE rn = 1
),
frequency AS (
    SELECT
        user_id,
        COUNT(DISTINCT order_id) AS total_orders
    FROM user_orders
    GROUP BY user_id
),
basket_size AS (
    SELECT
        o.user_id,
        AVG(item_count) AS avg_basket_size
    FROM (
        SELECT
            order_id,
            COUNT(*) AS item_count
        FROM order_products_all
        GROUP BY order_id
    ) b
    JOIN orders o
        ON o.order_id = b.order_id
    GROUP BY o.user_id
),
rfm_base AS (
    SELECT
        f.user_id,
        r.recency_days,
        f.total_orders,
        bs.avg_basket_size
    FROM frequency f
    JOIN recency r
        ON r.user_id = f.user_id
    JOIN basket_size bs
        ON bs.user_id = f.user_id
),
rfm_with_flag AS (
    SELECT
        *,
        CASE
            WHEN total_orders = 1 THEN 1
            ELSE 0
        END AS is_one_time_customer
    FROM rfm_base
),
recency_ranked AS (
    SELECT
        *,
        NTILE(4) OVER (
            ORDER BY recency_days ASC
        ) AS recency_quartile
    FROM rfm_with_flag
    WHERE recency_days IS NOT NULL
),
final_rfm AS (
    SELECT
        r.user_id,
        r.recency_days,
        r.total_orders,
        r.avg_basket_size,
        r.is_one_time_customer,
        rr.recency_quartile
    FROM rfm_with_flag r
    LEFT JOIN recency_ranked rr
        ON rr.user_id = r.user_id
)
SELECT
    user_id,
    recency_days,
    total_orders,
    ROUND(avg_basket_size, 2) AS avg_basket_size,
    is_one_time_customer,
    recency_quartile,
    NTILE(4) OVER (
        ORDER BY total_orders DESC
    ) AS frequency_quartile,
    NTILE(4) OVER (
        ORDER BY avg_basket_size DESC
    ) AS basket_size_quartile
FROM final_rfm
ORDER BY user_id;

-- Analyse average order intervals associated with products and classify purchase cadence.
-- Note: Excludes NULL days_since_prior_order values and groups products into
--       purchase cadence categories based on their average observed order intervals.
WITH product_gaps AS (
    SELECT
        op.product_id,
        op.order_id,
        o.days_since_prior_order
    FROM order_products_all op
    JOIN orders o
        ON o.order_id = op.order_id
    WHERE o.days_since_prior_order IS NOT NULL
)
SELECT
    p.product_id,
    p.product_name,
    COUNT(DISTINCT pg.order_id) AS observations,
    ROUND(AVG(pg.days_since_prior_order), 1) AS avg_days_between_purchase,
    CASE
        WHEN AVG(pg.days_since_prior_order) <= 8
            THEN 'Weekly staple'
        WHEN AVG(pg.days_since_prior_order) <= 16
            THEN 'Bi-weekly'
        WHEN AVG(pg.days_since_prior_order) <= 35
            THEN 'Monthly'
        ELSE 'Occasional'
    END AS purchase_cadence
FROM product_gaps pg
JOIN products p
    ON p.product_id = pg.product_id
GROUP BY
    p.product_id,
    p.product_name
HAVING COUNT(DISTINCT pg.order_id) >= 50
ORDER BY avg_days_between_purchase;

-- ============================================================================
-- SECTION 4: REPORTING VIEWS & BI TABLES
-- ============================================================================

-- Denormalized product dimension view with aisle and department labels
CREATE OR ALTER VIEW dbo.dim_products AS
SELECT DISTINCT
    p.product_id,
    p.product_name,
    a.aisle,
    d.department
FROM products p
LEFT JOIN aisles a ON p.aisle_id = a.aisle_id
LEFT JOIN departments d ON p.department_id = d.department_id;

-- Basket-size summary metrics
WITH basket_sizes AS (
    SELECT order_id, COUNT(*) AS items_in_order
    FROM order_products_all
    GROUP BY order_id
),
stats AS (
    SELECT
        ROUND(AVG(items_in_order), 2) AS avg_basket_size,
        MIN(items_in_order) AS min_basket_size,
        MAX(items_in_order) AS max_basket_size,
        STDEV(items_in_order) AS stddev_basket_size
    FROM basket_sizes
),
median AS ( 
    SELECT DISTINCT
        PERCENTILE_CONT(0.5)
            WITHIN GROUP (ORDER BY items_in_order)
            OVER () AS median_basket_size
    FROM basket_sizes
)
SELECT
    s.avg_basket_size,
    m.median_basket_size,
    s.min_basket_size,
    s.max_basket_size,
    s.stddev_basket_size
INTO dbo.mv_basket_size_stats
FROM stats s
CROSS JOIN median m;

-- Basket-size distribution table
WITH basket_sizes AS (
    SELECT order_id, COUNT(*) AS items_in_order
    FROM order_products_all
    GROUP BY order_id
)
SELECT items_in_order, COUNT(*) AS num_orders
INTO dbo.mv_basket_size_distribution
FROM basket_sizes
GROUP BY items_in_order
ORDER BY items_in_order;

CREATE CLUSTERED INDEX IX_mv_basket_dist
    ON dbo.mv_basket_size_distribution(items_in_order);

-- Basket size trend by day of week and hour of day
WITH basket_sizes AS (
    SELECT o.order_id, o.order_dow, o.order_hour_of_day,
           COUNT(op.product_id) AS items_in_order
    FROM orders o
    JOIN order_products_all op 
        ON op.order_id = o.order_id
    GROUP BY o.order_id, o.order_dow, o.order_hour_of_day
)
SELECT
    order_dow,
    order_hour_of_day,
    COUNT(*) AS num_orders,
    ROUND(AVG(items_in_order), 2) AS avg_basket_size,
    ROUND(AVG(AVG(items_in_order)) OVER (PARTITION BY order_dow), 2) AS avg_basket_size_for_dow
INTO dbo.mv_basket_trend_dow_hour
FROM basket_sizes
GROUP BY order_dow, order_hour_of_day
ORDER BY order_dow, order_hour_of_day;

CREATE CLUSTERED INDEX IX_mv_basket_trend 
    ON dbo.mv_basket_trend_dow_hour(order_dow, order_hour_of_day);

-- Top-200 product reorder streak summaries
WITH user_product_orders AS (
    SELECT
        o.user_id, op.product_id, o.order_number,
        LAG(o.order_number) OVER (
            PARTITION BY o.user_id, op.product_id ORDER BY o.order_number
        ) AS prev_order_number
    FROM orders o
    JOIN order_products_all op ON op.order_id = o.order_id
),
streak_flags AS (
    SELECT user_id, product_id, order_number,
        CASE WHEN prev_order_number IS NOT NULL AND order_number - prev_order_number = 1
             THEN 0 ELSE 1 END AS is_new_streak
    FROM user_product_orders
),
streak_groups AS (
    SELECT user_id, product_id, order_number,
        SUM(is_new_streak) OVER (
            PARTITION BY user_id, product_id ORDER BY order_number ROWS UNBOUNDED PRECEDING
        ) AS streak_id
    FROM streak_flags
),
streak_summary AS (
    SELECT user_id, product_id, streak_id,
        COUNT(*) AS streak_length,
        MIN(order_number) AS streak_start_order,
        MAX(order_number) AS streak_end_order
    FROM streak_groups
    GROUP BY user_id, product_id, streak_id
)
SELECT TOP 200
    ss.product_id,
    p.product_name,
    COUNT(*) AS total_streaks,
    ROUND(AVG(CAST(ss.streak_length AS DECIMAL(18,2))), 2) AS avg_streak_length,
    MAX(ss.streak_length) AS longest_streak,
    SUM(CASE WHEN ss.streak_length >= 2 THEN 1 ELSE 0 END) AS repeat_streaks,
    ROUND(100.0 * SUM(CASE WHEN ss.streak_length >= 2 THEN 1 ELSE 0 END) / COUNT(*), 1) AS pct_repeat_streaks
INTO dbo.mv_streak_summary_by_product
FROM streak_summary ss
JOIN products p ON p.product_id = ss.product_id
GROUP BY ss.product_id, p.product_name
HAVING COUNT(*) >= 50
ORDER BY pct_repeat_streaks DESC;

CREATE CLUSTERED INDEX IX_mv_streak_summary 
    ON dbo.mv_streak_summary_by_product(pct_repeat_streaks DESC);

-- Product-level reorder rates for products with at least 50 purchases
SELECT
    p.product_id,
    p.product_name,
    COUNT(*) AS times_purchased,
    SUM(op.reordered) AS times_reordered,
    ROUND(
        CAST(SUM(op.reordered) AS DECIMAL(10,4))
        / COUNT(*), 4) AS reorder_rate
INTO dbo.mv_reorder_rate_by_product
FROM order_products_all op
JOIN products p 
    ON p.product_id = op.product_id
GROUP BY p.product_id, p.product_name
HAVING COUNT(*) >= 50

CREATE CLUSTERED INDEX IX_mv_reorder_product 
    ON dbo.mv_reorder_rate_by_product(reorder_rate DESC);

-- Reorder rates by department and aisle
SELECT
    d.department,
    a.aisle,
    COUNT(*) AS times_purchased,
    ROUND(
        CAST(SUM(op.reordered) AS DECIMAL(18,4))
        / COUNT(*), 4) AS reorder_rate
INTO dbo.mv_reorder_rate_by_aisle
FROM order_products_all op
JOIN products p 
    ON p.product_id = op.product_id
JOIN aisles a
    ON a.aisle_id = p.aisle_id
JOIN departments d
    ON d.department_id = p.department_id
GROUP BY d.department, a.aisle;

CREATE CLUSTERED INDEX IX_mv_reorder_aisle
    ON dbo.mv_reorder_rate_by_aisle(reorder_rate DESC);

-- Habit, Trial, and Mixed product classifications
WITH product_reorder_stats AS (
    SELECT
        p.product_id,
        p.product_name,
        COUNT(*) AS times_purchased,
        ROUND(
        CAST(SUM(op.reordered) AS DECIMAL(10,4))
        / COUNT(*), 4) AS reorder_rate
    FROM order_products_all op
    JOIN products p 
        ON p.product_id = op.product_id
    GROUP BY p.product_id, p.product_name
    HAVING COUNT(*) >= 50
)
SELECT
    product_id,
    product_name,
    times_purchased,
    reorder_rate,
    CASE
        WHEN reorder_rate >= 0.90 THEN 'Habit product'
        WHEN reorder_rate <= 0.10 THEN 'Trial product'
        ELSE 'Mixed'
    END AS product_type
INTO dbo.mv_habit_vs_trial
FROM product_reorder_stats;

CREATE CLUSTERED INDEX IX_mv_habit_trial
    ON dbo.mv_habit_vs_trial(product_type);

-- Product-pair support and lift scores
WITH normal_orders AS (
    SELECT order_id
    FROM order_products_all_tbl
    GROUP BY order_id
    HAVING COUNT(*) <= 50
),
frequent_products AS (
    SELECT product_id
    FROM order_products_all_tbl t
    JOIN normal_orders n ON n.order_id = t.order_id
    GROUP BY product_id
    HAVING COUNT(DISTINCT t.order_id) >= 500
),
filtered AS (
    SELECT t.order_id, t.product_id
    FROM order_products_all_tbl t
    JOIN normal_orders n ON n.order_id = t.order_id
    WHERE t.product_id IN (SELECT product_id FROM frequent_products)
),
total_orders AS (
    SELECT COUNT(DISTINCT order_id) AS n 
    FROM filtered
),
product_order_counts AS (
    SELECT product_id, COUNT(DISTINCT order_id) AS order_count
    FROM filtered
    GROUP BY product_id
),
pair_counts AS (
    SELECT
        a.product_id AS product_a,
        b.product_id AS product_b,
        COUNT_BIG(*) AS pair_count
    FROM filtered  a
    JOIN filtered  b
        ON a.order_id = b.order_id
       AND a.product_id < b.product_id
    GROUP BY a.product_id, b.product_id
    HAVING COUNT_BIG(*) >= 100
)
SELECT
    pa.product_name AS product_a_name,
    pb.product_name AS product_b_name,
    poc_a.order_count AS product_a_count,
    poc_b.order_count AS product_b_count,
    pc.pair_count,
    ROUND(CAST(pc.pair_count AS DECIMAL(18,6)) / t.n, 6) AS support,
    ROUND(
        (CAST(pc.pair_count AS DECIMAL(18,6)) / t.n)
        / ((CAST(poc_a.order_count AS DECIMAL(18,6)) / t.n)
           * (CAST(poc_b.order_count AS DECIMAL(18,6)) / t.n))
    , 2) AS lift
INTO dbo.mv_product_pair_lift
FROM pair_counts pc
CROSS JOIN total_orders t
JOIN product_order_counts poc_a 
    ON poc_a.product_id = pc.product_a
JOIN product_order_counts poc_b 
    ON poc_b.product_id = pc.product_b
JOIN products pa 
    ON pa.product_id = pc.product_a
JOIN products pb 
    ON pb.product_id = pc.product_b
 
CREATE INDEX idx_mv_pair_lift
    ON dbo.mv_product_pair_lift(lift DESC);

-- Top 5 co-purchased product pairs per department
WITH normal_orders AS (
    SELECT order_id
    FROM order_products_all_tbl
    GROUP BY order_id
    HAVING COUNT(*) <= 50
),
filtered AS (
    SELECT t.order_id, t.product_id
    FROM order_products_all_tbl t
    JOIN normal_orders n ON n.order_id = t.order_id
),
pair_counts AS (
    SELECT
        a.product_id AS product_a,
        b.product_id AS product_b,
        p1.department_id,
        COUNT_BIG(*) AS pair_count
    FROM filtered a
    JOIN filtered b
        ON a.order_id = b.order_id
       AND a.product_id < b.product_id
    JOIN products p1
        ON p1.product_id = a.product_id
    JOIN products p2
        ON p2.product_id = b.product_id
       AND p2.department_id = p1.department_id
    GROUP BY
        a.product_id,
        b.product_id,
        p1.department_id
    HAVING COUNT_BIG(*) >= 25
),
ranked_pairs AS (
    SELECT
        d.department,
        pa.product_name AS product_a_name,
        pb.product_name AS product_b_name,
        pc.pair_count,
        DENSE_RANK() OVER (
            PARTITION BY pc.department_id
            ORDER BY pc.pair_count DESC
        ) AS rank_in_department
    FROM pair_counts pc
    JOIN departments d
        ON d.department_id = pc.department_id
    JOIN products pa
        ON pa.product_id = pc.product_a
    JOIN products pb
        ON pb.product_id = pc.product_b
)
SELECT
    department,
    rank_in_department,
    product_a_name,
    product_b_name,
    pair_count
INTO dbo.mv_department_pair_rankings
FROM ranked_pairs
WHERE rank_in_department <= 5;

CREATE CLUSTERED INDEX IX_mv_dept_pairs
    ON dbo.mv_department_pair_rankings(department, rank_in_department);

-- User-level RFM and basket-size quartile segmentation
WITH user_orders AS (
    SELECT
        user_id,
        order_id,
        order_number,
        days_since_prior_order
    FROM orders
),
recency AS (
    SELECT
        user_id,
        days_since_prior_order AS recency_days
    FROM (
        SELECT
            user_id,
            days_since_prior_order,
            ROW_NUMBER() OVER (
                PARTITION BY user_id
                ORDER BY order_number DESC
            ) AS rn
        FROM user_orders
    ) x
    WHERE rn = 1
),
frequency AS (
    SELECT
        user_id,
        COUNT(DISTINCT order_id) AS total_orders
    FROM user_orders
    GROUP BY user_id
),
basket_size AS (
    SELECT
        o.user_id,
        AVG(item_count) AS avg_basket_size
    FROM (
        SELECT
            order_id,
            COUNT(*) AS item_count
        FROM order_products_all
        GROUP BY order_id
    ) b
    JOIN orders o
        ON o.order_id = b.order_id
    GROUP BY o.user_id
),
rfm_base AS (
    SELECT
        f.user_id,
        r.recency_days,
        f.total_orders,
        bs.avg_basket_size
    FROM frequency f
    JOIN recency r
        ON r.user_id = f.user_id
    JOIN basket_size bs
        ON bs.user_id = f.user_id
),
rfm_with_flag AS (
    SELECT
        *,
        CASE
            WHEN total_orders = 1 THEN 1
            ELSE 0
        END AS is_one_time_customer
    FROM rfm_base
),
recency_ranked AS (
    SELECT
        *,
        NTILE(4) OVER (
            ORDER BY recency_days ASC
        ) AS recency_quartile
    FROM rfm_with_flag
    WHERE recency_days IS NOT NULL
),
final_rfm AS (
    SELECT
        r.user_id,
        r.recency_days,
        r.total_orders,
        r.avg_basket_size,
        r.is_one_time_customer,
        rr.recency_quartile
    FROM rfm_with_flag r
    LEFT JOIN recency_ranked rr
        ON rr.user_id = r.user_id
)
SELECT
    user_id,
    recency_days,
    total_orders,
    ROUND(avg_basket_size, 2) AS avg_basket_size,
    is_one_time_customer,
    recency_quartile,
    NTILE(4) OVER (
        ORDER BY total_orders DESC
    ) AS frequency_quartile,
    NTILE(4) OVER (
        ORDER BY avg_basket_size DESC
    ) AS basket_size_quartile
INTO dbo.mv_customer_segmentation
FROM final_rfm;

CREATE CLUSTERED INDEX IX_mv_customer_segmentation_user_id
    ON dbo.mv_customer_segmentation(user_id);

-- Product reorder cadence tiers
WITH product_gaps AS (
    SELECT
        op.product_id,
        op.order_id,
        o.days_since_prior_order
    FROM order_products_all op
    JOIN orders o
        ON o.order_id = op.order_id
    WHERE o.days_since_prior_order IS NOT NULL
)
SELECT
    p.product_id,
    p.product_name,
    COUNT(DISTINCT pg.order_id) AS observations,
    ROUND(AVG(pg.days_since_prior_order), 1) AS avg_days_between_purchase,
    CASE
        WHEN AVG(pg.days_since_prior_order) <= 8
            THEN 'Weekly staple'
        WHEN AVG(pg.days_since_prior_order) <= 16
            THEN 'Bi-weekly'
        WHEN AVG(pg.days_since_prior_order) <= 35
            THEN 'Monthly'
        ELSE 'Occasional'
    END AS purchase_cadence
INTO dbo.mv_time_to_reorder
FROM product_gaps pg
JOIN products p
    ON p.product_id = pg.product_id
GROUP BY
    p.product_id,
    p.product_name
HAVING COUNT(DISTINCT pg.order_id) >= 50;

CREATE CLUSTERED INDEX IX_mv_time_reorder
    ON dbo.mv_time_to_reorder(purchase_cadence);
