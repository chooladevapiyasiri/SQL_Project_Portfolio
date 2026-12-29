# London Inside Airbnb Pricing Analysis

## Executive Summary

This project analyses London Airbnb supply, pricing, neighbourhood benchmarks, housing saturation, and host review-activity cohorts by building a Microsoft SQL Server (`InsideAirbnbAnalytics`) analytics pipeline and BI-ready reporting layer. Staging tables, data-quality checks, window-function pricing views, materialized summary tables, and an Excel analytics dashboard turn raw Inside Airbnb CSV exports into a single source of truth for Excel, Power BI, or Tableau.

## Project Objectives

- Build an idempotent SQL Server (`InsideAirbnbAnalytics`) schema with raw landing, typed staging, and BI-ready objects
- Load, validate, and clean London listing and review summary CSV files while auditing dropped/unpriced records
- Benchmark listing prices within each neighbourhood using percentile ranks, quartiles, medians, and rankings
- Aggregate neighbourhood KPIs (supply, average/median price, superhost share, booked nights, and share of city supply)
- Measure neighbourhood saturation and flag high-risk entire-home supply concentrations
- Track host review-activity cohorts using first-review months as a proxy when `host_since` is unpopulated
- Expose a flattened reporting view (`dbo.vw_bi_main_fact`) and Excel dashboard for Power BI, Tableau, and stakeholder reporting

## Overview of the Data

The database, **`InsideAirbnbAnalytics`**, is built around raw/staged CSV imports, analytical views, and summary reporting tables:

- **`dbo.raw_listings` & `dbo.stg_listings`** — raw CSV landing and typed staging tables for London listings (`id`, `host_id`, `host_is_superhost`, `neighbourhood`, `latitude`, `longitude`, `room_type`, `price`, `minimum_nights`, `availability_365`, `number_of_reviews`, `number_of_reviews_ltm`, `last_review`, `reviews_per_month`)
- **`dbo.raw_reviews` & `dbo.stg_reviews`** — raw and typed review summary records (`listing_id`, `review_date`)
- **`dbo.tbl_neighbourhood_kpis`** — materialized borough/neighbourhood summary (`total_listings`, `avg_price`, `median_price`, `superhost_rate`, `avg_booked_nights`, `city_total_listings`, `pct_of_city_supply`)
- **`dbo.tbl_neighbourhood_saturation`** — materialized supply and risk table (`total_listings`, `priced_listings`, `unpriced_listings`, `pct_unpriced`, `pct_entire_home`, `avg_listings_per_neighbourhood`, `saturation_index`, `saturation_flag`)
- **`dbo.tbl_host_cohort_retention`** — materialized host review-activity cohort table (`cohort_month`, `cohort_hosts`, `months_since_first_review`, `active_hosts`, `retention_rate`)

> **Data Notes:** In the London snapshot, **59,905 of 91,954 listings (65%)** had a usable positive price for pricing views, and `host_since` was unpopulated, so cohorts reflect **host review-activity retention** (first recorded review month), not confirmed host retention.

## Database Design & Analytical Views

Core views and reporting tables sit on top of the staged data to simplify BI consumption:

- **`dbo.vw_listings_clean`** — Cleaned Listing View: standardizes `is_superhost`, parses currency strings into `DECIMAL(10,2)` prices, derives `reviews_per_month` from trailing 12-month reviews, and computes `estimated_booked_nights` (`365 - availability_365`).

<p align="center">
  <img src="Images/01.png" alt="Cleaned Listing View Output" width="750">
  <br>
  <em>Cleaned Listing View (dbo.vw_listings_clean)</em>
</p>

- **`dbo.vw_price_percentile_by_neighbourhood`** — Neighbourhood Price Position View: computes `PERCENT_RANK()`, `NTILE(4)` quartiles, median variance (`PERCENTILE_CONT`), neighbourhood average price, and `ROW_NUMBER()` rankings within each neighbourhood.

<p align="center">
  <img src="Images/02.png" alt="Price Position Within Each Neighbourhood Output" width="750">
  <br>
  <em>Price Position Within Each Neighbourhood (dbo.vw_price_percentile_by_neighbourhood)</em>
</p>

- **`dbo.tbl_neighbourhood_kpis`** — Neighbourhood KPI Summary: aggregates listing counts, average/median prices, superhost rates, average booked nights, and city supply share into one row per neighbourhood.

<p align="center">
  <img src="Images/03.png" alt="Neighbourhood KPI Summary Output" width="750">
  <br>
  <em>Neighbourhood KPI Summary (dbo.tbl_neighbourhood_kpis)</em>
</p>

- **`dbo.vw_listings_all` & `dbo.tbl_neighbourhood_saturation`** — Supply & Saturation Analysis: retains unpriced listings to calculate `pct_unpriced`, `pct_entire_home`, `saturation_index`, and `saturation_flag` (`High saturation risk`, `Above average`, `Below average`).

<p align="center">
  <img src="Images/04.png" alt="Neighbourhood Saturation Results Output" width="750">
  <br>
  <em>Neighbourhood Saturation Results (dbo.tbl_neighbourhood_saturation)</em>
</p>

- **`dbo.tbl_host_cohort_retention`** — Host Review-Activity Cohorts: groups hosts by their first review month and measures active-host share across subsequent months (validated at 100% in month 0).

<p align="center">
  <img src="Images/05.png" alt="Cohort Baseline Month-0 Validation Output" width="750">
  <br>
  <em>Cohort Baseline Validation — Month-0 Activity Rate</em>
</p>

<p align="center">
  <img src="Images/06.png" alt="Example Cohort Retention Reporting Query Output" width="750">
  <br>
  <em>Example Cohort Retention Query (2026-01-01 Cohort)</em>
</p>

- **`dbo.vw_bi_main_fact`** — BI Export View: joins cleaned listings, neighbourhood price percentiles, and saturation flags into a single fact view for Power BI, Tableau, or Excel.

## Excel Dashboard & Reporting

An interactive Excel dashboard (**Inside Airbnb London | Advanced Analytics Dashboard**) connects live formulas and dropdown filters (`Room Type`, `Superhost`, `Price Band`) to the SQL Server pipeline outputs:

<p align="center">
  <img src="Images/Inside_Airbnb_London_Dashboard_Image.png" alt="Inside Airbnb London Excel Dashboard" width="750">
  <br>
  <em>Inside Airbnb London — Advanced Analytics Dashboard (Excel)</em>
</p>

- **Executive KPI Cards:** Tracks **59,905** total priced listings, **£248.35** average price, **25.0%** superhost rate, and **142.9** estimated booked nights
- **Pricing & Room-Type Breakdown:** Highlights Top 10 neighbourhoods by median price (led by Westminster at $282) alongside listing counts and average prices by room type (`Entire Home/Apt`, `Private Room`, `Shared Room`, `Hotel Room`)
- **Supply vs. Price & Saturation Leaderboard:** Plots borough supply against median price and ranks top saturation markets (Westminster, Kensington and Chelsea, Tower Hamlets, Hackney, Camden)
- **Host Review-Activity Cohort Heatmap:** Visualizes monthly review-activity retention across 2025 cohorts from Month 0 to Month 12
- **Geospatial Borough Map & Explorer:** Embeds a London listing density/price heatmap preview with a link to the interactive Kepler.gl map

## Tech Stack

- **Database:** Microsoft SQL Server (T-SQL)
- **Concepts:** `BULK INSERT`, `TRY_CAST` / `NULLIF` staging, idempotent `DROP ... IF EXISTS`, CTEs, window functions (`PERCENT_RANK`, `NTILE`, `PERCENTILE_CONT`, `AVG ... OVER`, `ROW_NUMBER`), cohort `DATEDIFF(MONTH, ...)` analysis, materialized summary tables, and BI reporting views
- **Visualization:** Microsoft Excel (formula-connected dashboard, dropdown filters, cohort heatmap, scatter/bar visuals), Kepler.gl, and Power BI / Tableau (connected to `dbo.vw_bi_main_fact` and summary tables)

## Conclusion

This project demonstrates an end-to-end SQL Server geospatial and pricing analytics workflow—moving from UTF-8 CSV ingestion and price-quality auditing to neighbourhood percentile benchmarking, saturation risk flagging, host review-activity cohorts, and an Excel/BI reporting layer to support pricing, supply, and market-health decisions.
