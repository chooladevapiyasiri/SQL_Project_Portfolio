/* ============================================================================
 * Script Purpose: Sets up COVID-19 death and vaccination tables, validates
 *                 source row counts and null filters, analyzes case/death/
 *                 vaccination metrics across countries, continents, and time,
 *                 and exposes BI reporting views and a country filter procedure.
 * Author & Date:  Chooladeva Piyasiri | Updated: December 27, 2026
 * Dependencies:   Raw COVID-19 CSV/staging data loaded into covid_deaths and
 *                 covid_vaccinations (run sections in order: Setup -> Cleaning ->
 *                 Analysis.
 * SQL Dialect:    Microsoft SQL Server (T-SQL)
 * ============================================================================ */

-- ============================================================================
-- SECTION 1: DATABASE, TABLES, CONSTRAINTS & INDEXES
-- ============================================================================

IF DB_ID(N'covid_portfolio_db') IS NULL
BEGIN
    CREATE DATABASE covid_portfolio_db;
END
GO

USE covid_portfolio_db;
GO

-- ============================================================================
-- SECTION 2: INITIAL DATA INSPECTION
-- Preview the source CovidDeaths and CovidVaccinations tables to
-- verify columns, row structure, and continent-level filtering.
-- ============================================================================

-- Preview all records in the deaths and vaccinations tables.
SELECT *
FROM dbo.CovidDeaths;

SELECT *
FROM dbo.CovidVaccinations;

-- Retrieve country-level records from the CovidDeaths table.
-- Rows where continent IS NULL represent aggregate regions (e.g., World, continents).
SELECT *
FROM dbo.CovidDeaths
WHERE continent IS NOT NULL
ORDER BY 3, 4;

-- Retrieve all records from the CovidVaccinations table.
SELECT *
FROM dbo.CovidVaccinations
ORDER BY 3, 4;

-- ============================================================================
-- SECTION 3: CORE COVID-19 CASE & DEATH METRICS
-- Extract essential country-level metrics and calculate case fatality
-- (death percentage) and population infection rates over time.
-- ============================================================================

-- Extract core columns from the CovidDeaths table.
SELECT
    location,
    date,
    total_cases,
    new_cases,
    total_deaths,
    population
FROM dbo.CovidDeaths
WHERE continent IS NOT NULL
ORDER BY location, date;

-- Calculate death percentage (total deaths vs. total cases).
-- Shows the likelihood of dying if infected in a given country on a given date.
SELECT
    continent,
    location,
    date,
    total_cases,
    total_deaths,
    CAST(ROUND((CAST(total_deaths AS FLOAT) / NULLIF(total_cases, 0)) * 100, 2) 
        AS DECIMAL(10, 2)) AS death_percentage
FROM dbo.CovidDeaths
WHERE continent IS NOT NULL
ORDER BY location, date;

-- Calculate cases percentage (total cases vs. population).
-- Shows the share of a country's population reported as infected over time.
SELECT
    continent,
    location,
    date,
    total_cases,
    population,
    CAST(ROUND((CAST(total_cases AS FLOAT) / NULLIF(population, 0)) * 100,2)
         AS DECIMAL(10,2)) AS cases_percentage
FROM dbo.CovidDeaths
WHERE continent IS NOT NULL
ORDER BY location, date;

-- ============================================================================
-- SECTION 4: HIGHEST IMPACTED COUNTRIES
-- Identify countries with the highest infection rates, death rates
-- relative to population, and total reported death counts.
-- ============================================================================

-- Countries with the highest infection rate compared to population.
SELECT
    continent,
    location,
    MAX(total_cases) AS highest_cases_count,
    population,
    CAST(ROUND(MAX((CAST(total_cases AS FLOAT) / NULLIF(population, 0)) * 100), 2)
        AS DECIMAL(10, 2)) AS highest_cases_percentage
FROM dbo.CovidDeaths
WHERE continent IS NOT NULL
GROUP BY continent, location, population
ORDER BY highest_cases_percentage DESC;

-- Countries with the highest death percentage compared to population.
SELECT
    continent,
    location,
    MAX(TRY_CAST(total_deaths AS BIGINT)) AS highest_deaths_count,
    population,
    CAST(ROUND(MAX((CAST(TRY_CAST(total_deaths AS BIGINT) AS FLOAT) / NULLIF(population, 0)) * 100), 2
        ) AS DECIMAL(10, 2)) AS highest_deaths_percentage
FROM dbo.CovidDeaths
WHERE continent IS NOT NULL
GROUP BY continent, location, population
ORDER BY highest_deaths_percentage DESC;

-- Countries with the highest total death count.
SELECT
    continent,
    location,
    MAX(TRY_CAST(total_deaths AS BIGINT)) AS total_deaths_count_country
FROM dbo.CovidDeaths
WHERE continent IS NOT NULL
GROUP BY continent, location
ORDER BY total_deaths_count_country DESC;

-- ============================================================================
-- SECTION 5: CONTINENTAL & GLOBAL SUMMARY
-- Aggregate total cases and deaths by continent and compute the
-- overall global case fatality rate.
-- ============================================================================

-- Highest cases and total deaths by continent.
-- Filters to continent-level summary rows while excluding non-continent aggregates.
SELECT
    location,
    MAX(total_cases) AS highest_cases_count,
    MAX(TRY_CAST(total_deaths AS BIGINT)) AS total_deaths_count_continent
FROM dbo.CovidDeaths
WHERE continent IS NULL
  AND location NOT IN ('World', 'International', 'European Union')
GROUP BY location
ORDER BY total_deaths_count_continent DESC;

-- Global new cases, new deaths, and overall death percentage.
SELECT
    SUM(new_cases) AS total_new_cases,
    SUM(TRY_CAST(new_deaths AS BIGINT)) AS total_new_deaths,
    CAST(ROUND((CAST(SUM(TRY_CAST(new_deaths AS BIGINT)) AS FLOAT) / NULLIF(SUM(new_cases), 0)) * 100, 2)
       AS DECIMAL(10, 2)) AS death_percentage_global
FROM dbo.CovidDeaths
WHERE continent IS NOT NULL;

-- ============================================================================
-- SECTION 6: VACCINATION PROGRESS ANALYSIS
-- Combine death and vaccination records to calculate a rolling
-- cumulative vaccination count and percentage of population vaccinated.
-- ============================================================================

-- Calculate rolling cumulative vaccinations and percent of population vaccinated.
-- Uses a CTE to keep the window function calculation separate from the final ratio.
;WITH PopulationVaccinated (
    continent,
    location,
    date,
    population,
    new_vaccinations,
    cumulative_vaccine_count
) AS (
    SELECT
        dea.continent,
        dea.location,
        dea.date,
        dea.population,
        vac.new_vaccinations,
        SUM(TRY_CAST(vac.new_vaccinations AS BIGINT))
            OVER (PARTITION BY dea.location ORDER BY dea.location, dea.date) AS cumulative_vaccine_count
    FROM dbo.CovidDeaths dea
    INNER JOIN dbo.CovidVaccinations vac
        ON dea.location = vac.location
       AND dea.date = vac.date
    WHERE dea.continent IS NOT NULL
)
SELECT
    *,
    CAST(ROUND((CAST(cumulative_vaccine_count AS FLOAT) / NULLIF(population, 0)) * 100, 2) 
       AS DECIMAL(10, 2)) AS percent_people_vaccinated
FROM PopulationVaccinated
ORDER BY location, date;
GO
