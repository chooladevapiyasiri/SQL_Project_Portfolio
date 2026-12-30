# E-Commerce Sales, Fulfillment & Customer Analytics (SQL)

## Executive Summary

This project analyses an end-to-end e-commerce operation, customer geography, product category demand, seller revenue, monthly and cumulative sales trends, high-value customers, and delivery fulfillment by building a relational SQL Server schema (`ecommerce_db`), analytical queries, and BI-ready reporting views. Pre-built views standardize delivery timeliness and customer spend summaries so downstream tools such as Power BI or Tableau can query a consistent reporting layer.

## Project Objectives

- Create an idempotent SQL Server (`ecommerce_db`) schema with primary and foreign key constraints across customers, orders, payments, products, sellers, order items, and geolocation
- Validate table row counts after loading raw source records
- Evaluate revenue by customer state, seller city, order month, and running cumulative totals
- Identify top-selling product categories, high-revenue sellers (`> 50,000`), and seller rankings (`RANK()`)
- Segment high-value customers above average order spend and surface the top 5 spenders
- Measure average delivery lead times and order fulfillment statuses (`Completed`, `Cancelled`, `Processing`)
- Expose reusable SQL views (`dbo.order_delivery_performance` and `dbo.customer_spending_summary`) for BI reporting

## Overview of the Data

The database, **`ecommerce_db`**, is structured around seven relational tables:

- **`customers`** — customer identifiers (`customer_id`, `customer_unique_id`), postal prefix, city, and state
- **`orders`** — order headers, fulfillment status, purchase timestamp, actual delivery date, and estimated delivery date
- **`payments`** — payment records keyed by `(order_id, payment_sequential)`, including payment type, installments, and payment value
- **`products`** — catalog attributes (`product_id`, weight in grams, and category name)
- **`sellers`** — seller identifiers, postal prefix, city, and state
- **`order_items`** — line items keyed by `(order_id, order_item_id)`, linking products, sellers, shipping limits, item price, freight value, and `total_price`
- **`geolocation`** — postal prefix coordinates (`lat`/`lng`), city, and state reference records

## Database Design & Analytical Views

Two SQL views sit on top of the core tables to simplify BI reporting:

- **`dbo.order_delivery_performance`** — Delivery Timeliness View: classifies each order as `On Time`, `Late`, or `Not Delivered` by comparing `order_delivered_customer_date` against `order_estimated_delivery_date`.
- **`dbo.customer_spending_summary`** — Customer Spend View: aggregates `total_orders`, `total_spent`, and `avg_order_value` by customer profile and location.

## Key Analysis & Query Outputs

- **Geographic & Category Performance:** Revenue concentrates in major states (led by `SP`, with `RJ` and `MG` behind) and urban seller hubs; `Bed & Bath`, health/beauty, and sports/leisure sit near the top of item volume.
- **Growth & Seasonality:** Order activity climbed through 2017–2018 (with months exceeding 5,000 orders from November 2017 to August 2018), alongside seller rankings and cumulative revenue curves.
- **Customer Value & Fulfillment:** Queries isolate customers exceeding average order spend, list the top 5 customers, measure an average delivery time of roughly 12 days for delivered orders, and group statuses (`96,478` delivered, `625` canceled, plus in-flight stages).

<p align="center">
  <img src="Images/1.png" alt="Total Revenue by Customer State" width="750">
  <br>
  <em>Total Revenue by Customer State</em>
</p>

<p align="center">
  <img src="Images/2.png" alt="Top 10 Best-Selling Product Categories" width="750">
  <br>
  <em>Top 10 Best-Selling Product Categories</em>
</p>

<p align="center">
  <img src="Images/3.png" alt="Monthly Revenue Trend" width="750">
  <br>
  <em>Monthly Revenue Trend</em>
</p>

<p align="center">
  <img src="Images/4.png" alt="Top 5 Customers by Total Spending" width="750">
  <br>
  <em>Top 5 Customers by Total Spending</em>
</p>

<p align="center">
  <img src="Images/5.png" alt="Order Status and Fulfillment Summary" width="750">
  <br>
  <em>Order Status &amp; Fulfillment Summary</em>
</p>

## Tech Stack

- **Database:** Microsoft SQL Server (T-SQL)
- **Concepts:** Relational keys & composite primary keys, `JOIN` aggregations, `HAVING` filters, `FORMAT` date bucketing, scalar/table subqueries, CTEs, `RANK()` and `SUM() OVER()` window functions, `DATEDIFF`, `CASE` classifications, and reporting views
- **Visualization:** Power BI / Tableau (compatible with `dbo.order_delivery_performance` and `dbo.customer_spending_summary`)

## Conclusion

This project demonstrates a practical SQL-to-BI e-commerce analytics workflow, combining normalized schema design, multi-table revenue and seller rankings, customer spend comparisons, delivery-SLA tracking, and reusable views to support merchandising, logistics, and retention decisions.
