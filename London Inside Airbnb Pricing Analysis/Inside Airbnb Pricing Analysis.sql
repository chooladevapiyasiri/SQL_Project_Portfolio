/* ============================================================================
 * Script Purpose: Creates the Inside Airbnb analytics schema, stages and cleans
 *                 listing and review data, analyzes neighborhood pricing,
 *                 superhost patterns, saturation, and review cohorts, and
 *                 exposes BI reporting views and tables.
 * Author & Date:  Chooladeva Piyasiri | Updated: December 11, 2026
 * Dependencies:   Raw Inside Airbnb CSV files (listings_trimmed.csv /
 *                 listings.csv.gz and reviews_summary.csv / reviews.csv.gz)
 *                 available at configured file paths.
 * SQL Dialect:    Microsoft SQL Server (T-SQL)
 * ============================================================================ */

-- ============================================================================
-- SECTION 1: DATABASE, RAW LANDING, STAGING & INDEXES
-- ============================================================================

-- Drop existing views and tables in dependency order to allow the script
-- to be executed again without object conflicts.
DROP VIEW IF EXISTS dbo.vw_bi_main_fact;
DROP VIEW IF EXISTS dbo.vw_listings_all;
DROP VIEW IF EXISTS dbo.vw_price_percentile_by_neighbourhood;
DROP VIEW IF EXISTS dbo.vw_listings_clean;
DROP TABLE IF EXISTS dbo.tbl_host_cohort_retention;
DROP TABLE IF EXISTS dbo.tbl_neighbourhood_saturation;
DROP TABLE IF EXISTS dbo.tbl_neighbourhood_kpis;
DROP TABLE IF EXISTS dbo.stg_reviews;
DROP TABLE IF EXISTS dbo.raw_reviews;
DROP TABLE IF EXISTS dbo.stg_listings;
DROP TABLE IF EXISTS dbo.raw_listings;
GO

IF DB_ID('InsideAirbnbAnalytics') IS NULL
BEGIN
    CREATE DATABASE InsideAirbnbAnalytics;
END
GO

USE InsideAirbnbAnalytics;
GO

CREATE TABLE dbo.stg_listings (
    id BIGINT NOT NULL PRIMARY KEY,
    listing_url NVARCHAR(300) NULL,
    name NVARCHAR(400) NULL,
    host_id BIGINT NULL,
    host_name NVARCHAR(200) NULL,
    host_since DATE NULL,
    host_is_superhost NVARCHAR(5) NULL,
    host_listings_count INT NULL,
    neighbourhood NVARCHAR(150) NULL,
    latitude DECIMAL(9,6) NULL,
    longitude DECIMAL(9,6) NULL,
    room_type NVARCHAR(50) NULL,
    price NVARCHAR(20) NULL,  
    minimum_nights NVARCHAR(50) NULL,
    number_of_reviews INT NULL,
    last_review DATE NULL,
    reviews_per_month DECIMAL(6,2) NULL,
    availability_365 INT NULL,
    number_of_reviews_ltm INT NULL
);
GO

CREATE TABLE dbo.raw_listings (
    id                      NVARCHAR(50),
    listing_url             NVARCHAR(500),
    name                    NVARCHAR(1000),
    host_id                 NVARCHAR(50),
    host_name               NVARCHAR(300),
    host_since              NVARCHAR(50),
    host_is_superhost       NVARCHAR(10),
    host_listings_count     NVARCHAR(50),
    neighbourhood           NVARCHAR(200),
    latitude                NVARCHAR(50),
    longitude               NVARCHAR(50),
    room_type               NVARCHAR(100),
    price                   NVARCHAR(50),
    minimum_nights          NVARCHAR(50),
    availability_365        NVARCHAR(50),
    number_of_reviews       NVARCHAR(50),
    number_of_reviews_ltm   NVARCHAR(50),
    last_review             NVARCHAR(50),
    reviews_per_month       NVARCHAR(50)
);
GO

-- ============================================================================
-- SECTION 2: LOAD, VALIDATE AND STAGE SOURCE DATA
-- Purpose: Import the listing and review CSV files, convert source values to
--          suitable data types, and check the raw and staged row counts.
-- ============================================================================

-- Note: Loads UTF-8 CSV data with quoted commas into dbo.raw_listings and records pre-clean counts.
BULK INSERT dbo.raw_listings
FROM 'E:\02- My Portfolio Work\2- SQL Work\SQL Server\Inside Airbnb — Geospatial & Pricing Analytics London\listings.csv\listings_trimmed.csv'   -- change to your path
WITH (
    FORMAT          = 'CSV',      
    FIELDQUOTE      = '"',
    FIRSTROW        = 2,          
    FIELDTERMINATOR = ',',
    ROWTERMINATOR   = '0x0a',
    CODEPAGE        = '65001',    
    TABLOCK
);
GO
-- Check how many listing records were loaded into the raw landing table.
SELECT COUNT(*) AS rows_loaded FROM dbo.raw_listings;

-- Clear the staging table before reloading it, preventing old rows from
-- remaining when the script is run again.
TRUNCATE TABLE dbo.stg_listings;

-- Convert raw text values into the staging table's target data types.
-- TRY_CAST returns NULL for values that cannot be converted; NULLIF changes
-- empty strings to NULL. Rows with an invalid listing ID are excluded.
INSERT INTO dbo.stg_listings (
    id, listing_url, name, host_id, host_name, host_since,
    host_is_superhost, host_listings_count, neighbourhood,
    latitude, longitude, room_type, price, minimum_nights,
    number_of_reviews, last_review, reviews_per_month,
    availability_365, number_of_reviews_ltm
)
SELECT
    TRY_CAST(id  AS BIGINT),
    listing_url,
    name,
    TRY_CAST(host_id  AS BIGINT),
    host_name,
    TRY_CAST(NULLIF(host_since, '')  AS DATE),
    NULLIF(host_is_superhost, ''),
    TRY_CAST(NULLIF(host_listings_count, '')  AS INT),
    neighbourhood,
    TRY_CAST(latitude  AS DECIMAL(9,6)),
    TRY_CAST(longitude AS DECIMAL(9,6)),
    room_type,
    NULLIF(price, ''),
    TRY_CAST(TRY_CAST(NULLIF(minimum_nights, '')  AS FLOAT)  AS INT),  -- "1.0" -> 1
    TRY_CAST(NULLIF(number_of_reviews, '')  AS INT),
    TRY_CAST(NULLIF(last_review, '')  AS DATE),
    TRY_CAST(NULLIF(reviews_per_month, '')  AS DECIMAL(6,2)),
    TRY_CAST(NULLIF(availability_365, '')  AS INT),
    TRY_CAST(NULLIF(number_of_reviews_ltm, '')  AS INT)
FROM dbo.raw_listings
WHERE TRY_CAST(id AS BIGINT) IS NOT NULL;
GO

-- Inspect the staged listing records after type conversion.
SELECT * FROM stg_listings

SELECT 
    COUNT(*) AS total_rows,
    COUNT(reviews_per_month) AS non_null_count,
    COUNT(*) - COUNT(reviews_per_month) AS null_count,
    ROUND((COUNT(*) - COUNT(reviews_per_month)) * 100.0 / COUNT(*), 2) AS null_percentage
FROM dbo.stg_listings;

-- Compare raw and staged listing row counts to check whether records were
-- lost during conversion and staging.
SELECT
    (SELECT COUNT(*) FROM dbo.raw_listings)  AS raw_rows,       
    (SELECT COUNT(*) FROM dbo.stg_listings)  AS staged_rows;  

-- Spot-check selected fields to confirm that CSV values were loaded into
-- the expected columns.
SELECT TOP 5 id, host_is_superhost, neighbourhood, room_type, price,
             minimum_nights, availability_365, number_of_reviews_ltm
FROM dbo.stg_listings;

-- Recreate the raw reviews landing table before importing the review file.
CREATE TABLE dbo.raw_reviews 
(listing_id NVARCHAR(50),
review_date NVARCHAR(50));

-- Import the review summary CSV into the raw landing table.
BULK INSERT dbo.raw_reviews
FROM 'E:\02- My Portfolio Work\2- SQL Work\SQL Server\Inside Airbnb — Geospatial & Pricing Analytics London\reviews_summary.csv'
WITH (
FORMAT='CSV', 
FIRSTROW=2, 
FIELDTERMINATOR=',', 
ROWTERMINATOR='0x0a', 
CODEPAGE='65001', 
TABLOCK);

-- Recreate the typed review staging table.
CREATE TABLE dbo.stg_reviews (
    listing_id BIGINT NOT NULL,
    review_date DATE NULL
);

-- Convert listing IDs and review dates to BIGINT and DATE. Rows with an
-- invalid listing ID are excluded; invalid dates become NULL.
INSERT INTO dbo.stg_reviews (listing_id, review_date)
SELECT TRY_CAST(listing_id  AS BIGINT),
TRY_CAST(review_date  AS DATE)
FROM dbo.raw_reviews
WHERE TRY_CAST(listing_id  AS BIGINT) IS NOT NULL;
GO

-- Inspect the staged review records.
SELECT * FROM stg_reviews;
SELECT
    (SELECT COUNT(*) FROM dbo.raw_reviews)  AS raw_rows,       
    (SELECT COUNT(*) FROM dbo.stg_reviews)  AS staged_rows;

-- ============================================================================
-- SECTION 3: CLEANED LISTING VIEW AND DATA QUALITY CHECKS
-- Purpose: Standardise listing fields, convert prices to numeric values,
--          derive review-intensity and booked-night proxies, and assess
--          which listings are excluded because they lack a usable price.
-- ============================================================================

-- Create a reusable cleaned view. It standardises selected fields and keeps
-- only listings with a valid positive price for pricing-related analysis.
CREATE VIEW dbo.vw_listings_clean AS
SELECT
    id,
    host_id,
    CASE WHEN host_is_superhost = 't' THEN 1 
    ELSE 0 END AS is_superhost,
    ISNULL(host_listings_count, 0)  AS host_listings_count,
    neighbourhood,
    latitude,
    longitude,
    room_type,
    -- strip "$" and "," from the text price field and cast to money
    TRY_CAST(REPLACE(REPLACE(price, '$', ''), ',', '')  AS DECIMAL(10,2)) AS price,
    minimum_nights,
    ISNULL(number_of_reviews, 0) AS number_of_reviews,
    ISNULL(number_of_reviews_ltm, 0) AS number_of_reviews_ltm,
    last_review,
    -- reviews_per_month is empty in the London snapshot, so it is derived
    -- from the trailing-12-month review count (a recent-demand proxy)
    CAST(ISNULL(number_of_reviews_ltm, 0) / 12.0 
          AS DECIMAL(6,2)) AS reviews_per_month,
    ISNULL(availability_365, 0) AS availability_365,
    -- occupancy proxy used throughout: booked nights = 365 - available nights
    (365 - ISNULL(availability_365, 0)) AS estimated_booked_nights
FROM dbo.stg_listings
WHERE TRY_CAST(REPLACE(REPLACE(price, '$', ''), ',', '')  AS DECIMAL(10,2)) IS NOT NULL
  AND TRY_CAST(REPLACE(REPLACE(price, '$', ''), ',', '')  AS DECIMAL(10,2)) > 0;
GO

-- The London snapshot has no populated host_since field, so cohorts are defined by each host’s first received review 
-- (first-activity cohort). Hosts with no reviews are excluded.

-- Review the cleaned listing records.
SELECT *
FROM dbo.vw_listings_clean;

-- Count listings retained in the cleaned view after price validation.
SELECT COUNT(*) AS rows_in_clean_view FROM dbo.vw_listings_clean;
-- 59,905 of 91,954 London listings (65%) had a usable price and were included in pricing analysis; 
-- listings without a price were excluded.

-- Break down excluded listings by blank, unparseable or zero price values.
SELECT
    SUM(CASE WHEN NULLIF(price, '') IS NULL THEN 1 ELSE 0 END)  AS blank_price,
    SUM(CASE WHEN NULLIF(price, '') IS NOT NULL
              AND TRY_CAST(REPLACE(REPLACE(price,'$',''),',','')  AS DECIMAL(10,2)) IS NULL
             THEN 1 ELSE 0 END)  AS unparseable_price,
    SUM(CASE WHEN TRY_CAST(REPLACE(REPLACE(price,'$',''),',','')  AS DECIMAL(10,2)) = 0
             THEN 1 ELSE 0 END)  AS zero_price
FROM dbo.stg_listings;

-- Compare selected listing characteristics between records with a usable
-- positive price and records excluded from the cleaned pricing view.
SELECT
    CASE WHEN TRY_CAST(REPLACE(REPLACE(price,'$',''),',','') AS DECIMAL(10,2)) > 0
         THEN 'Kept (has price)' ELSE 'Dropped (no price)' END  AS price_status,
    COUNT(*)  AS listings,
    AVG(CAST(availability_365 AS FLOAT))  AS avg_availability_365,
    AVG(CAST(number_of_reviews_ltm AS FLOAT))  AS avg_reviews_ltm,
    AVG(CASE WHEN host_is_superhost = 't' THEN 1.0 ELSE 0 END)  AS superhost_rate,
    AVG(CASE WHEN room_type = 'Entire home/apt' THEN 1.0 ELSE 0 END)  AS pct_entire_home
FROM dbo.stg_listings
GROUP BY CASE WHEN TRY_CAST(REPLACE(REPLACE(price,'$',''),',','')  AS DECIMAL(10,2)) > 0
              THEN 'Kept (has price)' ELSE 'Dropped (no price)' END;

-- ============================================================================
-- SECTION 4: PRICE POSITION WITHIN EACH NEIGHBOURHOOD
-- Purpose: Compare each listing's price with other listings in the same
--          neighbourhood using percentile ranks, quartiles and median prices.
-- ============================================================================

-- Create a view containing neighbourhood-level price comparisons for each
-- listing. Window functions calculate ranks and neighbourhood benchmarks.
CREATE VIEW dbo.vw_price_percentile_by_neighbourhood AS
SELECT
    id,
    neighbourhood,
    room_type,
    price,
    -- percentile rank of this listing's price within its neighbourhood (0-1)
    PERCENT_RANK() OVER (PARTITION BY neighbourhood ORDER BY price) AS price_percentile_rank,
    -- quartile bucket 1 (cheapest) - 4 (most expensive) within neighbourhood
    NTILE(4) OVER (PARTITION BY neighbourhood ORDER BY price) AS price_quartile,
    -- how far this listing sits from its neighbourhood's median price
    price - PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY price)
            OVER (PARTITION BY neighbourhood) AS price_vs_neighbourhood_median,
    -- neighbourhood average price, repeated on every row for easy Power BI use
    AVG(price) OVER (PARTITION BY neighbourhood) AS neighbourhood_avg_price,
    ROW_NUMBER() OVER (PARTITION BY neighbourhood ORDER BY price DESC, id) AS rank_within_neighbourhood
FROM dbo.vw_listings_clean;
GO

-- View the records
SELECT TOP 100 *
FROM dbo.vw_price_percentile_by_neighbourhood
ORDER BY neighbourhood, price;

-- ============================================================================
-- SECTION 5: NEIGHBOURHOOD KPI SUMMARY
-- Purpose: Aggregate listing supply, average and median prices, superhost
--          share and estimated booked nights into one row per neighbourhood.
-- ============================================================================

-- Calculate the neighbourhood median price for each listing. The median is
-- repeated across the neighbourhood's rows so it can be aggregated later.
;WITH listing_metrics  AS (
    SELECT
        neighbourhood,
        price,
        is_superhost,
        estimated_booked_nights,

        PERCENTILE_CONT(0.5)
            WITHIN GROUP (ORDER BY price)
            OVER (PARTITION BY neighbourhood)  AS median_price

    FROM dbo.vw_listings_clean
),
listing_counts  AS (
    SELECT
        neighbourhood,
        COUNT(*) AS total_listings,
        AVG(price) AS avg_price,
        MAX(median_price) AS median_price,
        AVG(CAST(is_superhost AS FLOAT))  AS superhost_rate,
        AVG(CAST(estimated_booked_nights  AS FLOAT))  AS avg_booked_nights

    FROM listing_metrics
    GROUP BY neighbourhood
),
city_totals AS (
    SELECT COUNT(*)  AS city_total_listings
    FROM dbo.vw_listings_clean
)
SELECT
    lc.neighbourhood,
    lc.total_listings,
    lc.avg_price,
    lc.median_price,
    lc.superhost_rate,
    lc.avg_booked_nights,
    ct.city_total_listings,
    CAST(lc.total_listings AS FLOAT)
        / NULLIF(ct.city_total_listings, 0) AS pct_of_city_supply
INTO dbo.tbl_neighbourhood_kpis
FROM listing_counts lc
CROSS JOIN city_totals ct;
GO

-- Verify the output
SELECT *
FROM dbo.tbl_neighbourhood_kpis
ORDER BY total_listings DESC;

-- ============================================================================
-- SECTION 6: NEIGHBOURHOOD LISTING SATURATION
-- Purpose: Measure listing supply using all listings, including those without
--          a published price, and flag neighbourhoods with relatively high
--          supply and a high share of entire-home listings.
-- ============================================================================

-- Create a supply view that retains all staged listings, including
--     listings without a usable published price.
CREATE VIEW dbo.vw_listings_all AS
SELECT
    id,
    host_id,
    CASE WHEN host_is_superhost = 't' THEN 1 ELSE 0 END  AS is_superhost,
    neighbourhood,
    room_type,
    ISNULL(availability_365, 0)  AS availability_365,
    ISNULL(number_of_reviews_ltm, 0)  AS number_of_reviews_ltm,
    -- 1 = has a published price on the scrape date, 0 = no price shown
    CASE WHEN TRY_CAST(REPLACE(REPLACE(price, '$', ''), ',', '')  AS DECIMAL(10,2)) > 0
         THEN 1 ELSE 0 END  AS has_price
FROM dbo.stg_listings;
GO

-- Aggregate listing supply by neighbourhood and calculate the
--     saturation index against the average neighbourhood listing count.
;WITH nbhd_supply AS (
    SELECT
        neighbourhood,
        COUNT(*)  AS total_listings,
        SUM(has_price)  AS priced_listings,
        COUNT(*) - SUM(has_price)  AS unpriced_listings,
        SUM(CASE WHEN room_type = 'Entire home/apt' THEN 1 ELSE 0 END)  AS entire_home_count,
        CAST(SUM(CASE WHEN room_type = 'Entire home/apt' THEN 1 ELSE 0 END) AS FLOAT)
            / COUNT(*)   AS pct_entire_home
    FROM dbo.vw_listings_all
    WHERE neighbourhood IS NOT NULL
    GROUP BY neighbourhood
),

-- Calculate the average number of listings per neighbourhood as the
-- baseline used by the saturation index.
city_avg AS (
    SELECT AVG(CAST(total_listings AS FLOAT)) AS avg_listings_per_neighbourhood
    FROM nbhd_supply
)
SELECT
    n.neighbourhood,
    n.total_listings,
    n.priced_listings,
    n.unpriced_listings,
    -- share of this neighbourhood's supply that looks dormant
    CAST(n.unpriced_listings AS FLOAT) / n.total_listings  AS pct_unpriced,
    n.pct_entire_home,
    ca.avg_listings_per_neighbourhood,
    -- saturation index > 1: more listings than the average neighbourhood
    n.total_listings / ca.avg_listings_per_neighbourhood  AS saturation_index,
    CASE
        WHEN n.total_listings / ca.avg_listings_per_neighbourhood > 1.5
             AND n.pct_entire_home > 0.7 THEN 'High saturation risk'
        WHEN n.total_listings / ca.avg_listings_per_neighbourhood > 1.0   THEN 'Above average'
        ELSE 'Below average'
    END  AS saturation_flag
INTO dbo.tbl_neighbourhood_saturation
FROM nbhd_supply n
CROSS JOIN city_avg ca;
GO

-- Review neighbourhood saturation results, starting with the highest
-- saturation index.
SELECT *
FROM dbo.tbl_neighbourhood_saturation
ORDER BY saturation_index DESC;

-- ============================================================================
-- SECTION 7: HOST REVIEW-ACTIVITY COHORT ANALYSIS
-- Purpose: Group hosts by the month of their first recorded review and
--          measure the share of each cohort receiving reviews in later months.
--          This measures review activity, not confirmed host retention.
-- ============================================================================
--    host_since is empty in the London snapshot, so a host's cohort is the
--    month of the first review received across any of their listings.
--    Retention = share of the cohort still receiving reviews N months later.
--    Uses vw_listings_all so reviews on unpriced listings still count.
--    Limitation: hosts with no reviews are excluded.
-- This analysis measures review activity, not necessarily host retention.
-- For example:
-- A host might still actively manage Airbnb listings but receive no reviews in a particular month.
-- A host with no review in a month is treated as inactive for that month.
-- Hosts with multiple listings are counted once per activity month.
-- Therefore, this metric is more accurately described as host review-activity
-- retention rather than confirmed host retention.

-- Link reviews to their listing hosts and assign each review to a calendar
-- month. Each row represents a review event associated with a host.
;WITH host_reviews AS (
    -- one row per review, tagged with the host who owns the listing
    SELECT
        l.host_id,
        DATEFROMPARTS(YEAR(r.review_date), MONTH(r.review_date), 1) AS activity_month
    FROM dbo.stg_reviews r
    INNER JOIN dbo.vw_listings_all l ON l.id = r.listing_id
    WHERE r.review_date IS NOT NULL
      AND l.host_id IS NOT NULL
),
host_cohort AS (
    -- cohort = the host's earliest activity month
    SELECT host_id, MIN(activity_month) AS cohort_month
    FROM host_reviews
    GROUP BY host_id
),
cohort_activity AS (
    -- hosts from each cohort that were active in each later month
    SELECT
        hc.cohort_month,
        hr.activity_month,
        DATEDIFF(MONTH, hc.cohort_month, hr.activity_month) AS months_since_first_review,
        COUNT(DISTINCT hc.host_id)                           AS active_hosts
    FROM host_cohort hc
    INNER JOIN host_reviews hr ON hr.host_id = hc.host_id
    GROUP BY hc.cohort_month, hr.activity_month
),
-- Calculate the total number of hosts in each first-review cohort.
cohort_size AS (
    SELECT cohort_month, COUNT(*) AS cohort_hosts
    FROM host_cohort
    GROUP BY cohort_month
)
SELECT
    ca.cohort_month,
    cs.cohort_hosts,
    ca.months_since_first_review,
    ca.active_hosts,
    CAST(ca.active_hosts AS FLOAT) / cs.cohort_hosts AS retention_rate
INTO dbo.tbl_host_cohort_retention
FROM cohort_activity ca
INNER JOIN cohort_size cs ON cs.cohort_month = ca.cohort_month;
GO

-- Validate the cohort baseline: every host in a cohort has a first review
-- in month 0, so the month-0 activity rate should be 100%.
SELECT TOP 10 *
FROM dbo.tbl_host_cohort_retention
WHERE months_since_first_review = 0
ORDER BY cohort_month DESC;

-- Example reporting query: display the monthly review-activity retention
-- results for a selected first-review cohort.
-- And describe the metric as:
-- Measures the percentage of hosts who received at least one review in each subsequent month after their
-- first recorded review. Hosts are counted once per month, regardless of the number of listings or reviews received."
SELECT
    cohort_month,
    cohort_hosts,
    months_since_first_review,
    active_hosts,
    CAST(retention_rate * 100 AS DECIMAL(10,2)) AS retention_percentage
FROM dbo.tbl_host_cohort_retention
WHERE cohort_month = '2026-01-01'
ORDER BY months_since_first_review;
GO
    
-- ============================================================================
-- 8. BI-READY EXPORT VIEW
--    Combine cleaned listing details, neighbourhood price-position measures
--    and saturation indicators into one view for Power BI or Tableau.
-- ============================================================================
CREATE VIEW dbo.vw_bi_main_fact AS
SELECT
    l.id,
    l.neighbourhood,
    l.latitude,
    l.longitude,
    l.room_type,
    l.price,
    l.is_superhost,
    l.number_of_reviews,
    l.reviews_per_month,
    l.estimated_booked_nights,
    l.availability_365,
    p.price_percentile_rank,
    p.price_quartile,
    p.price_vs_neighbourhood_median,
    s.saturation_index,
    s.saturation_flag
FROM dbo.vw_listings_clean l
LEFT JOIN dbo.vw_price_percentile_by_neighbourhood p ON p.id = l.id
LEFT JOIN dbo.tbl_neighbourhood_saturation s  ON s.neighbourhood = l.neighbourhood;
