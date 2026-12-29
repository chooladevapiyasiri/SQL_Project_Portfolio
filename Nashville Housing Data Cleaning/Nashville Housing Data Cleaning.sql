/* ============================================================================
 * Script Purpose: Creates the HousingData schema, validates and cleans raw
 *                 property sales records (dates, addresses, flags, duplicates),
 *                 runs summary checks, and exposes a cleaned BI view.
 * Author & Date:  Chooladeva Piyasiri | Updated: December 27, 2026
 * Dependencies:   Raw housing CSV/staging dataset loaded into dbo.housing_data
 *                 (run sections in order: Setup -> Cleaning -> Analysis -> Views).
 * SQL Dialect:    Microsoft SQL Server (T-SQL)
 * ============================================================================ */

-- ============================================================================
-- SECTION 1: DATABASE, TABLE & INDEX SETUP
-- ============================================================================

DROP TABLE IF EXISTS dbo.HousingData;
GO

IF DB_ID(N'HousingData') IS NULL
BEGIN
    CREATE DATABASE HousingData;
END;
GO

USE HousingData;
GO

-- Create Table
CREATE TABLE HousingData (
    UniqueID INT,
    ParcelID NVARCHAR(50),
    LandUse NVARCHAR(100),
    PropertyAddress NVARCHAR(255),
    SaleDate DATETIME,
    SalePrice INT,
    LegalReference NVARCHAR(100),
    SoldAsVacant NVARCHAR(10),
    OwnerName NVARCHAR(255),
    OwnerAddress NVARCHAR(255),
    Acreage FLOAT,
    TaxDistrict NVARCHAR(100),
    LandValue FLOAT,
    BuildingValue FLOAT,
    TotalValue FLOAT,
    YearBuilt FLOAT,
    Bedrooms FLOAT,
    FullBath FLOAT,
    HalfBath FLOAT
);
GO

-- ============================================================================
-- SECTION 2: INITIAL DATA VALIDATION
-- Inspect the loaded source data and record the initial row count.
-- ============================================================================

-- Review the source records.
Select *
From HousingData;

-- Record the number of rows before cleaning.
SELECT COUNT(*) AS row_count FROM HousingData;

-- ============================================================================
-- SECTION 3: STANDARDISE SALE DATE
-- Create a DATE field containing the sale date without its time.
-- ============================================================================

-- Preview the conversion from DATETIME to DATE.
Select SaleDate,
CONVERT(Date,SaleDate) AS saleDateConverted
From HousingData;

-- Add a column for the converted sale date.
ALTER TABLE HousingData
ADD saleDateConverted DATE;

-- Populate the new column with the date portion of SaleDate.
UPDATE HousingData
SET saleDateConverted = CONVERT(DATE, SaleDate);

-- ============================================================================
-- SECTION 4: FILL MISSING PROPERTY ADDRESSES
-- Use another record with the same ParcelID to fill a missing
-- PropertyAddress when a non-NULL matching address exists.
-- ============================================================================

-- Identify records with missing property addresses.
Select *
From HousingData
Where PropertyAddress is null
order by ParcelID

-- Find records sharing a ParcelID where one has an address and the other
-- does not. UniqueID prevents a row from matching itself.
Select a.ParcelID, a.PropertyAddress, b.ParcelID, b.PropertyAddress, ISNULL(a.PropertyAddress,b.PropertyAddress)
From HousingData a
JOIN HousingData b
	on a.ParcelID = b.ParcelID
	AND a.[UniqueID ] <> b.[UniqueID ]
Where a.PropertyAddress is null;

-- Fill missing property addresses using a matching ParcelID.
Update a
SET PropertyAddress = ISNULL(a.PropertyAddress,b.PropertyAddress)
From HousingData a
JOIN HousingData b
	on a.ParcelID = b.ParcelID
	AND a.[UniqueID ] <> b.[UniqueID ]
Where a.PropertyAddress is null

-- ============================================================================
-- SECTION 5: SPLIT PROPERTY ADDRESS INTO ADDRESS AND CITY
-- Separate the combined PropertyAddress field at the comma delimiter.
-- ============================================================================

-- Inspect the original property address values.
Select PropertyAddress
From HousingData;

-- Preview the street address and city extraction. Rows without a comma are
-- excluded because CHARINDEX would otherwise produce an invalid substring
-- length for the first expression.
SELECT
SUBSTRING(PropertyAddress, 1, CHARINDEX(',', PropertyAddress) -1 ) as Address
, SUBSTRING(PropertyAddress, CHARINDEX(',', PropertyAddress) + 1 , LEN(PropertyAddress)) as Address
From HousingData;

-- Add columns for the separated street address and city.
ALTER TABLE HousingData
Add PropertySplitAddress Nvarchar(255);

ALTER TABLE HousingData
ADD PropertySplitCity NVARCHAR(255);

-- Populate the city portion after the comma.
Update HousingData
SET PropertySplitAddress = SUBSTRING(PropertyAddress, 1, CHARINDEX(',', PropertyAddress) -1 );

Update HousingData
SET PropertySplitCity = SUBSTRING(PropertyAddress, CHARINDEX(',', PropertyAddress) + 1 , LEN(PropertyAddress));

-- Review the original and split property address fields.
Select *
From HousingData;

-- ============================================================================
-- SECTION 6: SPLIT OWNER ADDRESS INTO ADDRESS, CITY AND STATE
-- Separate the comma-delimited OwnerAddress into three fields using
-- PARSENAME after replacing commas with periods.
-- ============================================================================

-- Inspect the original owner address values.
Select OwnerAddress
From HousingData;

-- Preview the split. PARSENAME reads the parts from right to left:
-- 3 = address, 2 = city, 1 = state.
-- This approach assumes three components and no periods within the values.
Select
PARSENAME(REPLACE(OwnerAddress, ',', '.') , 3),
PARSENAME(REPLACE(OwnerAddress, ',', '.') , 2),
PARSENAME(REPLACE(OwnerAddress, ',', '.') , 1)
From HousingData;

-- Add columns for the separated owner address components.
ALTER TABLE HousingData
Add OwnerSplitAddress Nvarchar(255);

ALTER TABLE HousingData
Add OwnerSplitCity Nvarchar(255);

ALTER TABLE HousingData
Add OwnerSplitState Nvarchar(255);

-- Populate the owner street address.
Update HousingData
SET OwnerSplitAddress = PARSENAME(REPLACE(OwnerAddress, ',', '.') , 3);

-- Populate the owner city.
Update HousingData
SET OwnerSplitCity = PARSENAME(REPLACE(OwnerAddress, ',', '.') , 2);

-- Populate the owner state.
Update HousingData
SET OwnerSplitState = PARSENAME(REPLACE(OwnerAddress, ',', '.') , 1);

-- Review the split owner address fields.
Select *
From HousingData;

-- ============================================================================
-- SECTION 7: STANDARDIzE SOLD-AS-VACANT VALUES
-- Replace Y and N with Yes and No while retaining other values.
-- ============================================================================

-- Check distinct values and their frequencies before standardization.
Select Distinct(SoldAsVacant), Count(SoldAsVacant)
From HousingData
Group by SoldAsVacant
order by 2;

-- Preview the standardized vacancy labels.
Select SoldAsVacant
, CASE When SoldAsVacant = 'Y' THEN 'Yes'
	   When SoldAsVacant = 'N' THEN 'No'
	   ELSE SoldAsVacant
	   END
From HousingData;

-- Apply the standardized labels.
Update HousingData
SET SoldAsVacant = CASE When SoldAsVacant = 'Y' THEN 'Yes'
	   When SoldAsVacant = 'N' THEN 'No'
	   ELSE SoldAsVacant
END;

-- ============================================================================
-- SECTION 8: IDENTIFY AND REMOVE DUPLICATES
-- Identify repeated records using ParcelID, PropertyAddress, SalePrice,
-- SaleDate and LegalReference, retaining the row with the lowest ID.
-- ============================================================================

-- Number records within each matching group. The first row is retained.
WITH RowNumCTE AS(
Select *,
	ROW_NUMBER() OVER (
	    PARTITION BY ParcelID,PropertyAddress,SalePrice,SaleDate,LegalReference
	    ORDER BY UniqueID
	) row_num

From HousingData)

-- Review records marked as duplicates (row_num greater than 1).
Select *
From RowNumCTE
Where row_num > 1
Order by PropertyAddress;

-- Delete duplicate rows while keeping the first row in each group.
WITH RowNumCTE AS(
Select *,
    ROW_NUMBER() OVER (
        PARTITION BY ParcelID, PropertyAddress, SalePrice, SaleDate, LegalReference
        ORDER BY UniqueID
    ) row_num
From HousingData
)
DELETE
From RowNumCTE
Where row_num > 1;

-- ============================================================================
-- SECTION 9: REMOVE UNUSED SOURCE COLUMNS
-- Drop original fields that have been replaced by transformed
-- columns or are not required for the intended analysis.
-- ============================================================================

-- Remove the original owner address, tax district, property address and
-- datetime sale date. The split address fields and converted sale date remain.
ALTER TABLE HousingData
DROP COLUMN OwnerAddress, TaxDistrict, PropertyAddress, SaleDate;

-- ============================================================================
-- SECTION 10: FINAL DATA VALIDATION
-- Purpose: Review the cleaned records and compare the final row count with
--          the initial count to assess the effect of duplicate removal.
-- ============================================================================

-- Review the final cleaned dataset.
Select * 
From HousingData;

-- Count the records remaining after cleaning.
SELECT COUNT(*) AS row_count_after_cleaning 
FROM HousingData;
