# Pizza Sales Analysis

## Executive Summary

This project analyses a full pizza restaurant operation — sales, inventory, and staffing — by designing a relational SQL Server data warehouse (`PizzaSalesDW`) and building a four-page interactive Power BI dashboard on top of it[cite: 26]. SQL views pre-join and aggregate order, ingredient, inventory, and staff-rota data to power revenue, cost, and workforce reporting, giving the business a single, queryable source of truth across sales performance, ingredient stock levels, labor cost, and customer behaviour[cite: 26].

**Live Dashboard:** [View the interactive Power BI dashboard](https://app.powerbi.com/view?r=eyJrIjoiOGFiMTg2ZjMtNWJjYi00YzkyLWIzNTctY2IxMmU2YjQyMTljIiwidCI6IjUxYTBhNjljLTBlNGYtNGIzZC1iNjQyLTEyZTAxMzE5ODYzNSIsImMiOjh9)

## Project Objectives

- Design a normalised SQL Server database covering customers, orders, items, ingredients, inventory, staff, and shifts[cite: 26]
- Build analytical SQL views to pre-join and aggregate data for reporting[cite: 26]
- Track sales performance — revenue, order volume, order value, and product mix[cite: 26]
- Monitor ingredient usage and stock levels against inventory[cite: 26]
- Analyse staff scheduling and labor cost by shift and position[cite: 26]
- Understand customer ordering behaviour and delivery patterns[cite: 26]
- Visualise all of the above in an interactive, multi-page Power BI dashboard[cite: 26]

## Overview of the Data

The database, **PizzaSalesDW**, is structured around ten core tables[cite: 26]:

- **Customers** — customer ID, first name, and last name[cite: 26]
- **Address** — delivery addresses, city, and zipcode linked to orders[cite: 26]
- **Items** — pizza/menu items, including SKU, category, size, and price[cite: 26]
- **Ingredients** — ingredient ID, name, weight, unit of measurement, and price[cite: 26]
- **Inventory** — stock quantity per ingredient[cite: 26]
- **Recipe** — maps ingredients and required quantities to each menu item[cite: 26]
- **Staff** — staff members, position, and hourly rate[cite: 26]
- **Shifts** — shift definitions (`day_of_the_week`, `start_time`, `end_time`)[cite: 26]
- **Rotations** — the staff-to-shift schedule by date[cite: 26]
- **Orders** — each customer order, linking item, quantity, delivery flag, timestamp, and address[cite: 26]

## Database Design & Analytical Views

Four SQL views sit on top of the base tables to simplify reporting and pre-compute key metrics[cite: 26]:

- **`query_overview1`** — Order Overview: joins `Orders`, `Items`, `Address`, and `Customers` into a single order-level table (item, category, price, delivery address, and time of order) — the base table for all sales analysis[cite: 26].

<p align="center">
  <img src="Images/1.png" alt="Order Overview View Output" width="750">
  <br>
  <em>Order Overview View (query_overview1)</em>
</p>

- **`stock1`** — Stock & Ingredient Cost Analysis: joins `Orders` → `Items` → `Recipe` → `Ingredients` to compute ordered weight and ingredient cost per item, using `ingredient price ÷ ingredient weight` (guarded against zero) as the unit cost[cite: 26].

<p align="center">
  <img src="Images/2.png" alt="Recipe-Based Ingredient Cost View Output" width="750">
  <br>
  <em>Recipe-Based Ingredient Cost View (stock1)</em>
</p>

- **`query_inventory1`** — Inventory Analysis: compares total ordered ingredient weight against on-hand inventory weight to calculate `remaining_weight` per ingredient[cite: 26].

<p align="center">
  <img src="Images/3.png" alt="Inventory Usage and Remaining Stock View Output" width="750">
  <br>
  <em>Inventory Usage and Remaining Stock View (query_inventory1)</em>
</p>

- **`query_staff1`** — Staff Cost Analysis: joins `Rotations`, `Staff`, and `Shifts`, calculating hours worked per shift (handling overnight shifts that cross midnight) and the resulting staff cost (`hours × hourly_rate`)[cite: 26].

<p align="center">
  <img src="Images/4.png" alt="Staff Shift Cost View Output" width="750">
  <br>
  <em>Staff Shift Cost View (query_staff1)</em>
</p>

## Power BI Dashboard

The report is built as four linked pages, each driven by the SQL views above:

### 1. Dashboard (Sales Overview)
Headline sales KPIs — **Total Revenue, Total Orders, Avg Order Value, and Net Profit** — alongside sales by pizza category/name, order volume by hour, order type breakdown, and a geographic map of delivery cities, with slicers for interactive filtering.

### 2. Inventory & Ingredient Cost
Tracks **Total Ingredient Cost, Pizza Cost per item, and Most Used Ingredient**, alongside **Inventory Utilization %**, **Low Stock Count**, and **Percent Remaining** per ingredient — giving a clear view of stock health against ordered demand.

### 3. Staff & Labor Cost
Summarises **Total Staff Cost** and **Avg Hourly Cost**, broken down by staff position and hours worked per shift, to understand labor cost drivers across the rota.

### 4. Customer Insights
A searchable customer order table (name, delivery address/city, items ordered) with slicer-based filtering, supporting lookups into individual customer ordering behaviour and delivery patterns.

## Tech Stack

- **Database:** Microsoft SQL Server (T-SQL)[cite: 26]
- **Concepts:** Table design & foreign keys, idempotent DDL (`DROP ... IF EXISTS`, `CREATE OR ALTER VIEW`), analytical views, subqueries, `CASE` expressions, `DATEDIFF`/`DATEADD`-based shift calculations, cost/utilization calculated columns[cite: 26]
- **Visualization:** Power BI (DAX measures, interactive slicers, map visual, drill-through pages)[cite: 26]

## Conclusion

This project demonstrates an end-to-end SQL-to-BI workflow: a normalised relational schema, SQL views that translate raw transactional and operational data into report-ready metrics, and a Power BI dashboard that surfaces sales, inventory, staffing, and customer insights in one place — supporting decisions on pricing, stock replenishment, staffing levels, and customer/delivery strategy[cite: 26].
