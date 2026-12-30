# COVID-19 Deaths & Vaccinations Analysis (SQL)

## Executive Summary

This project analyses global and country-level COVID-19 trends — cases, case fatality rates, population infection and mortality impacts, continental summaries, and rolling vaccination progress — using Microsoft SQL Server (T-SQL) on top of the `covid_portfolio_db` database. Queries filter out aggregate rows where appropriate, guard against division by zero, and use CTEs with window functions to track cumulative vaccination coverage over time.

## Project Objectives

- Initialize the `covid_portfolio_db` database context and inspect source `CovidDeaths` and `CovidVaccinations` tables
- Separate country-level records (`continent IS NOT NULL`) from regional/aggregate rows
- Calculate daily case fatality rates (`death_percentage`) and population infection shares (`cases_percentage`)
- Rank countries by peak infection rate, mortality rate relative to population, and total reported deaths
- Summarize continental case/death totals and compute the global case fatality rate
- Join deaths and vaccinations to calculate rolling cumulative vaccinations and percentage of population vaccinated

## Overview of the Data

The analysis relies on two core tables inside **`covid_portfolio_db`**:

- **`dbo.CovidDeaths`** — daily location and date records covering `continent`, `location`, `date`, `population`, `total_cases`, `new_cases`, `total_deaths`, and `new_deaths`
- **`dbo.CovidVaccinations`** — daily location and date vaccination records including `new_vaccinations` (joined to `dbo.CovidDeaths` on `location` and `date`)

> **Data Notes:** Rows where `continent IS NULL` represent aggregate regions (such as continents, `World`, `International`, or `European Union`). Numeric text fields like `total_deaths`, `new_deaths`, and `new_vaccinations` are safely cast with `TRY_CAST(... AS BIGINT)`, and `NULLIF(..., 0)` prevents division-by-zero errors.

## Analysis & Query Outputs

### 1. Core Case & Death Rates
Computes `death_percentage` (total deaths vs. total cases) and `cases_percentage` (total cases vs. population) for country-level rows.

<p align="center">
  <img src="Images/1.png" alt="COVID-19 Death Percentage by Country and Date" width="750">
  <br>
  <em>Death Percentage (Total Deaths vs. Total Cases)</em>
</p>

### 2. Highest Impacted Countries
Ranks countries by highest infection share of population, highest death share of population, and highest total death counts.

<p align="center">
  <img src="Images/2.png" alt="Countries with Highest Total Death Counts" width="750">
  <br>
  <em>Countries Ranked by Total Death Count</em>
</p>

### 3. Continental & Global Summary
Aggregates continent-level totals (excluding `World`, `International`, and `European Union`) and calculates global `total_new_cases`, `total_new_deaths`, and `death_percentage_global`.

<p align="center">
  <img src="Images/3.png" alt="Highest Cases and Total Deaths by Continent" width="750">
  <br>
  <em>Continental Case and Death Summary</em>
</p>

<p align="center">
  <img src="Images/4.png" alt="Global Cases, Deaths, and Death Percentage" width="750">
  <br>
  <em>Global Case, Death, and Fatality Rate Summary</em>
</p>

### 4. Vaccination Progress
Uses a `PopulationVaccinated` CTE with `SUM(TRY_CAST(... AS BIGINT)) OVER (PARTITION BY dea.location ORDER BY dea.location, dea.date)` to track rolling vaccinations and `percent_people_vaccinated`.

<p align="center">
  <img src="Images/5.png" alt="Rolling Cumulative Vaccinations and Population Share" width="750">
  <br>
  <em>Rolling Cumulative Vaccinations &amp; Population Share</em>
</p>

## Tech Stack

- **Database:** Microsoft SQL Server (T-SQL)
- **Concepts:** `NULLIF`, `TRY_CAST`, `CAST`/`ROUND` percentage formatting, `GROUP BY` aggregations, `INNER JOIN`, CTEs, and partitioned `SUM() OVER()` window functions

## Conclusion

This project demonstrates practical T-SQL exploratory and comparative analytics—combining careful null/region filtering, safe type casting, regional rollups, and window-based vaccination tracking into a repeatable SQL workflow.
