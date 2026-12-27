# IBM HR Analytics, Employee Attrition & Performance

## Executive Summary

This project analyses workforce retention, compensation equity, promotion velocity, and employee performance by setting up a Microsoft SQL Server (`HR_Analytics`) analytical schema and building an interactive Power BI dashboard on top of it. Staged employee records, analytical queries, and SQL reporting views pre-compute attrition rates, peer and gender pay comparisons, and promotion benchmarks, giving HR and leadership a single, queryable source of truth across headcount stability, pay fairness, and career progression.

**Live Dashboard:** [View the interactive Power BI dashboard](https://app.powerbi.com/view?r=eyJrIjoiZTkwZjA1NTEtYjJkMS00N2FhLWI4NGItOGY2NjNhZDEwZDEyIiwidCI6IjZlMGNkZWVjLWQ4NWItNGQyOC04NWQwLTkxODBhMzBmNmI5MCIsImMiOjEwfQ%3D%3D)

## Project Objectives

- Build a repeatable SQL Server (`HR_Analytics`) setup and validation workflow for IBM HR employee attrition data
- Group employees into standardized tenure cohorts and stage analytical attributes for downstream querying
- Measure attrition counts and attrition rates across departments and tenure stages
- Evaluate compensation equity using peer-group benchmarks, pay bands, and role-level gender pay gap metrics
- Track promotion pace and stagnation rankings relative to departmental benchmarks
- Publish reusable SQL views (`dbo.vw_*`) to power an interactive Power BI dashboard

## Overview of the Data

The database, **`HR_Analytics`**, centers on a primary employee table and a staged tenure table:

- **`HR_Employee_Attrition`** — employee-level records (`EmployeeNumber` primary key) covering demographics (`Age`, `Gender`, `MaritalStatus`), role and organization (`Department`, `JobRole`, `JobLevel`, `BusinessTravel`, `DistanceFromHome`), compensation (`MonthlyIncome`, `MonthlyRate`, `DailyRate`, `HourlyRate`, `PercentSalaryHike`, `StockOptionLevel`), tenure and progression (`TotalWorkingYears`, `YearsAtCompany`, `YearsInCurrentRole`, `YearsSinceLastPromotion`, `YearsWithCurrManager`, `NumCompaniesWorked`), work patterns (`OverTime`, `StandardHours`, `Over18`), and survey/performance ratings (`Education`, `EducationField`, `EnvironmentSatisfaction`, `JobInvolvement`, `JobSatisfaction`, `PerformanceRating`, `RelationshipSatisfaction`, `WorkLifeBalance`, `TrainingTimesLastYear`)
- **`TenureStaging`** — staged analytical table derived from `HR_Employee_Attrition` with tenure cohorts (`0-2 yrs (New Hire)`, `3-5 yrs (Early Career)`, `6-10 yrs (Established)`, `11+ yrs (Veteran)`) and key attrition, pay, satisfaction, and work-life attributes

### Data Validation & Staging Output

Baseline row/null checks and staged tenure records verify data completeness before running comparative analyses.

<p align="center">
  <img src="Images/1.png" alt="Baseline Data Validation Query Output" width="750">
  <br>
  <em>Baseline Data Validation Query Output</em>
</p>

<p align="center">
  <img src="Images/2.png" alt="TenureStaging Query Output" width="750">
  <br>
  <em>TenureStaging Query Output</em>
</p>

## Database Design & Analytical Views

Five SQL views sit on top of the base table to simplify BI reporting and pre-compute key workforce metrics:

- **`dbo.vw_AttritionByTenure`** — Tenure & Attrition Base View: exposes employee attributes alongside `TenureBucket` and `TenureBucketSort` so tenure cohorts sort in logical progression order rather than alphabetically.
- **`dbo.vw_AttritionDepartmentTenure`** — Department & Tenure Attrition View: aggregates `HeadCount`, `AttritionCount`, and `AttritionRatePct` by `Department` and `TenureBucket`.
- **`dbo.vw_CompensationEquity`** — Peer Pay Equity View: compares each employee's `MonthlyIncome` against peer averages, medians (`PERCENTILE_CONT`), percentile rank (`PERCENT_RANK`), variance vs. peer average, and `±15%` `PayBandFlag` categories within the same department, job role, and job level.
- **`dbo.vw_GenderPayGap`** — Role Gender Pay Gap View: summarizes male and female headcounts, average monthly pay, and percentage pay differences by `JobRole` using `NULLIF` to guard against division by zero.
- **`dbo.vw_PromotionVelocity`** — Promotion & Stagnation View: calculates `YearsPerJobLevel`, `DeptAvgYearsSincePromotion`, `VsDeptBenchmark`, and `StagnationRankInDept` (`RANK()`) to highlight promotion pacing and tenure stagnation.

### SQL Analysis & View Output Tables

Key query and view outputs illustrating attrition by tenure, pay equity bands, gender pay gaps, and promotion stagnation:

<p align="center">
  <img src="Images/03.png" alt="Attrition by Department and Tenure Output" width="750">
  <br>
  <em>Attrition by Department and Tenure Output</em>
</p>

<p align="center">
  <img src="Images/4.png" alt="Compensation Equity and Pay Band Output" width="750">
  <br>
  <em>Compensation Equity and Pay Band Output</em>
</p>

<p align="center">
  <img src="Images/5.png" alt="Gender Pay Gap by Job Role Output" width="750">
  <br>
  <em>Gender Pay Gap by Job Role Output</em>
</p>

<p align="center">
  <img src="Images/6.png" alt="Promotion Velocity and Stagnation Rank Output" width="750">
  <br>
  <em>Promotion Velocity and Stagnation Rank Output</em>
</p>

## Power BI Dashboard

The report connects to the SQL Server views to support interactive exploration across attrition, compensation, and career progression:

### 1. Workforce & Attrition Overview
Tracks headcount, attrition counts, and attrition rates across departments and tenure stages, with interactive filters for slicing workforce segments.

### 2. Compensation & Pay Equity
Compares monthly compensation across job roles and levels, highlighting peer-group pay positioning, pay-band outliers, and role-level pay gaps.

### 3. Promotion Velocity & Retention Drivers
Examines promotion pacing, stagnation rankings, overtime, job satisfaction, and work-life balance alongside retention patterns.

## Tech Stack

- **Database:** Microsoft SQL Server (T-SQL)
- **Concepts:** Idempotent DDL (`DROP ... IF EXISTS`, `CREATE OR ALTER VIEW`), CTEs, staging tables (`SELECT ... INTO`), `CASE` expressions, window functions (`AVG ... OVER`, `PERCENTILE_CONT`, `PERCENT_RANK`, `RANK`), `NULLIF`, and safe percentage division
- **Visualization:** Power BI (interactive slicers, comparative visuals, and multi-page reporting connected to SQL views)

## Conclusion

This project demonstrates an end-to-end T-SQL to Power BI analytics workflow: validating and staging raw HR records, computing retention, compensation equity, and promotion metrics via analytical views, and presenting actionable workforce insights to support retention, pay review, and succession planning decisions.
