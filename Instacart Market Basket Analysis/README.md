# Instacart Market Basket Analysis

## Executive Summary

This project analyses Instacart grocery ordering patterns, basket sizes, repeat purchasing behavior, reorder streaks, product co-occurrence, customer segmentation, and purchase cadence using the competition dataset (anonymized sample of over 3 million grocery orders from more than 200,000 users) across SQL and an interactive Power BI dashboard. By combining order-product transaction records with order timing and product, aisle, and department metadata, the analysis surfaces basket size distributions, peak ordering windows, habitual vs. trial products, consecutive reorder streaks, high-lift item affinities, RFM-style customer quartiles, and replenishment intervals to support merchandising, bundling, and retention decisions.

**Live Dashboard:** [View the interactive Power BI dashboard](https://app.powerbi.com/view?r=eyJrIjoiZDkyMmEzODMtZTljNC00ODI3LTllZmItYzdiOTRmNTY5NmE4IiwidCI6IjZlMGNkZWVjLWQ4NWItNGQyOC04NWQwLTkxODBhMzBmNmI5MCIsImMiOjEwfQ%3D%3D)

## Project Objectives

- Combine prior and train order-product records into a unified order-level dataset and verify row counts prior to unioning
- Measure basket size distribution metrics (average, median, minimum, maximum, and standard deviation) across orders
- Analyse order volume and basket size trends across days of the week and hours of the day
- Identify consecutive reorder streaks at both the user-product level and product aggregate level
- Evaluate reorder rates across products (filtered to items with at least 50 purchases) and across aisles within departments
- Classify products into Habit, Trial, and Mixed reorder tiers
- Calculate support and lift for frequently co-purchased product pairs and rank top pairs within each department
- Segment customers using recency proxy, order frequency, and average basket size quartiles
- Measure average days between purchases to classify product replenishment cadence
- Visualise key market basket insights in an interactive Power BI dashboard

## Overview of the Data

The dataset is an anonymized sample of **over 3 million grocery orders** from **more than 200,000 Instacart users**, capturing the sequence of products purchased in each order, the day of week and hour the order was placed, and a relative measure of time between orders (`days_since_prior_order`). It comes as **6 CSV files** forming the relational schema:

| Table | Contents |
| :--- | :--- |
| `orders.csv` | One row per order: `user_id`, `order_number`, `order_dow`, `order_hour_of_day`, `days_since_prior_order` |
| `order_products__prior.csv` | Line items for all historical orders: `order_id`, `product_id`, `add_to_cart_order`, `reordered` |
| `order_products__train.csv` | Line items for the "most recent order" per user (use as your holdout/train set) |
| `products.csv` | `product_id`, `product_name`, `aisle_id`, `department_id` |
| `aisles.csv` | `aisle_id`, `aisle` name |
| `departments.csv` | `department_id`, `department` name |

<p align="center">
  <img src="Images/1.png" alt="Row count in prior and train order-product tables before unioning" width="750">
  <br>
  <em>Row count in prior and train order-product tables before unioning</em>
</p>

## Basket Size & Ordering Patterns

Aggregating line items per order reveals a right-skewed basket size distribution with an average of **10** items, a median of **8** items, a range from **1** to **145** items, and a standard deviation of roughly **7.54**, alongside clear shifts in order volume and average basket size across hours of the day.

<p align="center">
  <img src="Images/2.png" alt="Average, Median, Minimum, Maximum, and Standard Deviation of basket sizes (items per order)" width="750">
  <br>
  <em>Average, Median, Minimum, Maximum, and Standard Deviation of basket sizes (items per order)</em>
</p>

<p align="center">
  <img src="Images/3.png" alt="Full frequency distribution of orders by item count (basket size)" width="750">
  <br>
  <em>Full frequency distribution of orders by item count (basket size)</em>
</p>

<p align="center">
  <img src="Images/4.png" alt="Basket size trend by day of week and hour of day" width="750">
  <br>
  <em>Basket size trend by day of week and hour of day</em>
</p>

## Reorder Streaks, Tiers & Purchase Cadence

Tracking repeat purchases highlights multi-order consecutive streaks (reaching up to **100** consecutive orders on top streak items), high-reorder staples such as milk, sparkling/spring water, and fresh fruits across departments, product tier classifications (`Habit product` ≥ 90%, `Mixed`, and `Trial` ≤ 10%), and weekly replenishment intervals across high-frequency staples.

<p align="center">
  <img src="Images/5.png" alt="User-product consecutive reorder streaks with start and end order positions" width="750">
  <br>
  <em>User-product consecutive reorder streaks with start and end order positions</em>
</p>

<p align="center">
  <img src="Images/6.png" alt="Products with the longest consecutive reorder streaks and highest average streak lengths across users" width="750">
  <br>
  <em>Products with the longest consecutive reorder streaks and highest average streak lengths across users</em>
</p>

<p align="center">
  <img src="Images/7.png" alt="Reorder rate for products with at least 50 total purchases" width="750">
  <br>
  <em>Reorder rate for products with at least 50 total purchases</em>
</p>

<p align="center">
  <img src="Images/8.png" alt="Compare reorder rates across aisles within each department" width="750">
  <br>
  <em>Compare reorder rates across aisles within each department</em>
</p>

<p align="center">
  <img src="Images/9.png" alt="Classify products with at least 50 purchases into Habit, Trial, and Mixed reorder tiers" width="750">
  <br>
  <em>Classify products with at least 50 purchases into Habit, Trial, and Mixed reorder tiers</em>
</p>

<p align="center">
  <img src="Images/13.png" alt="Analyse average order intervals associated with products and classify purchase cadence" width="750">
  <br>
  <em>Analyse average order intervals associated with products and classify purchase cadence</em>
</p>

## Market Basket Affinity & Customer Segmentation

Co-occurrence scoring uncovers strong cross-selling lift among complementary items (such as fruit smoothies, non-dairy yogurts, and baby food varieties), department-level top product pairs (e.g., craft beers and wines in `alcohol`, stage 2 purees in `babies`, and bread/English muffins in `bakery`), and user-level RFM-style segmentation across recency, frequency, and basket size quartiles.

<p align="center">
  <img src="Images/10.png" alt="Identify frequently co-purchased product pairs and calculate their support and lift" width="750">
  <br>
  <em>Identify frequently co-purchased product pairs and calculate their support and lift</em>
</p>

<p align="center">
  <img src="Images/11.png" alt="Top 5 most co-purchased product pairs within each department" width="750">
  <br>
  <em>Top 5 most co-purchased product pairs within each department</em>
</p>

<p align="center">
  <img src="Images/12.png" alt="Customer segmentation using a recency proxy, order frequency, and average basket size quartiles" width="750">
  <br>
  <em>Customer segmentation using a recency proxy, order frequency, and average basket size quartiles</em>
</p>

## Power BI Dashboard

An interactive Power BI dashboard complements the SQL queries by presenting basket metrics, reorder behavior, department and aisle performance, and item relationships for visual exploration:

- **Basket & Timing Overview:** Tracks order volume, basket size distributions, and ordering patterns across days and hours
- **Repeat, Streak & Cadence Performance:** Highlights product reorder rates, habitual vs. trial segments, consecutive reorder streaks, and purchase intervals
- **Product Affinity & Customer Segments:** Surfaces high-lift co-purchased product pairs, top department bundles, and customer quartile segments to guide cross-merchandising and retention

## Tech Stack

- **Database & Querying:** SQL (data validation/row counts, `UNION` / aggregations, window functions for streak tracking, department rankings, and `NTILE` quartile segmentation, `CASE` tiering, and support/lift pair analysis)
- **Visualization:** Power BI (interactive visuals and filters linked to analytical outputs)

## Conclusion

This project demonstrates an end-to-end SQL and Power BI market basket analysis workflow, moving from row-count validation and basket size profiling to consecutive reorder streaks, product tiering, purchase cadence, customer quartile segmentation, and support/lift co-purchase scoring to inform assortment, retention, and cross-selling strategy.
