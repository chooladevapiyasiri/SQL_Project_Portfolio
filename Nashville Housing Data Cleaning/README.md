# Nashville Housing Data Cleaning (SQL)

## Executive Summary

This project demonstrates a structured end-to-end **data cleaning and standardization workflow** in Microsoft SQL Server (T-SQL) using the `Nashville_Housing_Data.xlsx` property sales dataset. The script transforms raw real estate transaction records inside the `HousingData` database—standardizing dates, imputing missing property addresses via self-joins, parsing delimited address strings, normalizing categorical flags, deduplicating repeated sales records, dropping unused source columns, and validating row counts before and after cleaning.

## Project Objectives

- Create an idempotent SQL Server database (`HousingData`) and staging table schema for property sales records
- Validate initial loaded row counts and inspect baseline data quality issues
- Standardize `SaleDate` from `DATETIME` to a clean `DATE` field (`saleDateConverted`)
- Populate missing `PropertyAddress` records using a self-join on matching `ParcelID` values
- Split combined `PropertyAddress` and `OwnerAddress` fields into atomic street address, city, and state columns
- Standardize `SoldAsVacant` categorical values (`Y`/`N` → `Yes`/`No`)
- Identify and remove duplicate property sales records using a CTE and `ROW_NUMBER()`
- Drop redundant source columns and verify final post-cleaning row counts

## Overview of the Data

The database, **`HousingData`**, centers on a single property sales table (`dbo.HousingData`) loaded from `Nashville_Housing_Data.xlsx`:

- **Identifiers & Land Use:** `UniqueID`, `ParcelID`, `LandUse`, `LegalReference`, `TaxDistrict`
- **Location & Owner Details:** `PropertyAddress`, `OwnerName`, `OwnerAddress`
- **Sale & Valuation:** `SaleDate`, `SalePrice`, `SoldAsVacant`, `LandValue`, `BuildingValue`, `TotalValue`
- **Property Characteristics:** `Acreage`, `YearBuilt`, `Bedrooms`, `FullBath`, `HalfBath`

## Data Cleaning Workflow

The T-SQL script executes ten sequential sections to clean and prepare `dbo.HousingData`:

1. **Database & Table Setup:** Drops any existing `dbo.HousingData` table, creates the `HousingData` database if missing, and initializes the 19-column schema.
2. **Initial Data Validation:** Inspects raw records and records the baseline row count (`row_count`) prior to transformation.
3. **Standardize Sale Date:** Adds `saleDateConverted` (`DATE`) and populates it via `CONVERT(DATE, SaleDate)` to strip the unused timestamp component.
4. **Fill Missing Property Addresses:** Uses a self-join on matching `ParcelID` (with `a.[UniqueID ] <> b.[UniqueID ]`) and `ISNULL()` to populate `NULL` `PropertyAddress` entries from sibling records.
5. **Split Property Address (`Address`, `City`):** Adds `PropertySplitAddress` and `PropertySplitCity`, separating the comma-delimited string with `SUBSTRING()` and `CHARINDEX()`.
6. **Split Owner Address (`Address`, `City`, `State`):** Adds `OwnerSplitAddress`, `OwnerSplitCity`, and `OwnerSplitState`, parsing components right-to-left via `PARSENAME(REPLACE(OwnerAddress, ',', '.'), 3|2|1)`.
7. **Standardize `SoldAsVacant` Flags:** Audits distinct values and frequencies, then applies a `CASE` statement to convert `'Y'` → `'Yes'` and `'N'` → `'No'` while preserving existing values.
8. **Identify & Remove Duplicates:** Uses a CTE (`RowNumCTE`) with `ROW_NUMBER()` partitioned by `ParcelID`, `PropertyAddress`, `SalePrice`, `SaleDate`, and `LegalReference` (ordered by `UniqueID`) to delete duplicate rows (`row_num > 1`) while retaining the first record.
9. **Remove Unused Source Columns:** Drops `OwnerAddress`, `TaxDistrict`, `PropertyAddress`, and `SaleDate`, retaining only the cleaned and atomic replacement columns.
10. **Final Data Validation:** Reviews the cleaned dataset and records `row_count_after_cleaning` to confirm the impact of duplicate removal.

## Tech Stack

- **Database:** Microsoft SQL Server (T-SQL)
- **Concepts:** DDL/DML (`CREATE`, `ALTER TABLE`, `UPDATE`, `DELETE`, `DROP COLUMN`), self-joins, `ISNULL()`, string parsing (`SUBSTRING`, `CHARINDEX`, `PARSENAME`, `REPLACE`), `CASE` expressions, CTEs, and `ROW_NUMBER()` deduplication

## Conclusion

This project showcases practical SQL Server data wrangling techniques essential for real-world ETL and BI preparation—converting messy, duplicated, and inconsistently formatted property sales data into a clean, analysis-ready table.
