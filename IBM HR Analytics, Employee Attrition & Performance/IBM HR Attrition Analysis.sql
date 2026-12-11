/* ============================================================================
 * Script Purpose: Sets up the HR analytics database, validates and stages
 *                 cleaned employee attrition records, runs tenure/compensation/
 *                 promotion analyses, and creates BI reporting views.
 * Author & Date:  Chooladeva Piyasiri Updated: December 11, 2026
 * Dependencies: Raw IBM HR Analytics Employee Attrition CSV imported into
 *                 stage/raw source (run sections in order: Setup -> Cleaning ->
 *                 Analysis -> Views).
 * SQL Dialect:    Microsoft SQL Server (T-SQL)
 * ============================================================================ */

-- ============================================================================
-- SECTION 1: DATABASE & TABLE SETUP
-- ============================================================================

-- Drop existing views and tables in dependency order to allow the script
-- to be executed again without object conflicts.
DROP VIEW IF EXISTS dbo.vw_promotion_velocity;
DROP VIEW IF EXISTS dbo.vw_gender_pay_gap;
DROP VIEW IF EXISTS dbo.vw_compensation_equity;
DROP VIEW IF EXISTS dbo.vw_attrition_department_tenure;
DROP VIEW IF EXISTS dbo.vw_attrition_by_tenure;
DROP TABLE IF EXISTS dbo.TenureStaging;
DROP TABLE IF EXISTS dbo.HR_Employee_Attrition;
GO


IF DB_ID(N'hr_Analytics') IS NULL
BEGIN
   CREATE Database HR_Analytics;
END
GO

USE HR_Analytics;
GO

CREATE TABLE HR_Employee_Attrition (
    Age TINYINT,
    Attrition VARCHAR(3),
    BusinessTravel VARCHAR(30),
    DailyRate INT,
    Department VARCHAR(30),
    DistanceFromHome INT,
    Education TINYINT,         
    EducationField VARCHAR(30),
    EmployeeCount TINYINT,
    EmployeeNumber INT PRIMARY KEY,
    EnvironmentSatisfaction TINYINT,       
    Gender VARCHAR(10),
    HourlyRate INT,
    JobInvolvement TINYINT,
    JobLevel TINYINT,
    JobRole VARCHAR(40),
    JobSatisfaction TINYINT,         
    MaritalStatus VARCHAR(15),
    MonthlyIncome INT,
    MonthlyRate INT,
    NumCompaniesWorked TINYINT,
    Over18 VARCHAR(1),
    OverTime VARCHAR(3),
    PercentSalaryHike TINYINT,
    PerformanceRating TINYINT,        
    RelationshipSatisfaction TINYINT,  
    StandardHours TINYINT,
    StockOptionLevel TINYINT,        
    TotalWorkingYears TINYINT,
    TrainingTimesLastYear TINYINT,
    WorkLifeBalance TINYINT,         
    YearsAtCompany TINYINT,
    YearsInCurrentRole TINYINT,
    YearsSinceLastPromotion TINYINT,
    YearsWithCurrManager TINYINT
);

-- ============================================================================
-- SECTION 2: DATA VALIDATION, DEDUPLICATION & STAGING
-- ============================================================================ 

-- Check baseline row count and null count across key analytical fields before cleaning
SELECT
    COUNT(*) AS TotalRows,
    SUM(CASE WHEN Department IS NULL THEN 1 ELSE 0 END) AS Null_Department,
    SUM(CASE WHEN MonthlyIncome IS NULL THEN 1 ELSE 0 END) AS Null_MonthlyIncome,
    SUM(CASE WHEN YearsAtCompany IS NULL THEN 1 ELSE 0 END) AS Null_YearsAtCompany
FROM dbo.HR_Employee_Attrition;

-- Create employee tenure buckets for analysis
-- Note: Uses a CASE statement to group employees into tenure categories
--       based on YearsAtCompany, while retaining relevant employee
--       attributes for further analysis.
WITH TenureBuckets AS (
    SELECT
        EmployeeNumber,
        Department,
        JobRole,
        Gender,
        Attrition,
        MonthlyIncome,
        JobLevel,
        YearsAtCompany,
        YearsSinceLastPromotion,
        TotalWorkingYears,
        OverTime,
        JobSatisfaction,
        WorkLifeBalance,

        CASE
            WHEN YearsAtCompany <= 2  THEN '0-2 yrs (New Hire)'
            WHEN YearsAtCompany <= 5  THEN '3-5 yrs (Early Career)'
            WHEN YearsAtCompany <= 10 THEN '6-10 yrs (Established)'
            ELSE '11+ yrs (Veteran)'
        END AS TenureBucket
    FROM dbo.HR_Employee_Attrition
)
SELECT * INTO TenureStaging FROM TenureBuckets;
 
SELECT * FROM TenureStaging;

-- ============================================================================
-- SECTION 3: ATTRITION, PAY EQUITY & PROMOTION ANALYSIS
-- ============================================================================

-- Attrition counts across tenure buckets by department
-- Note: Uses 100.0 multiplier to prevent integer division truncation and orders buckets chronologically.
SELECT
    Department,
    TenureBucket,
    COUNT(*) AS HeadCount,
    SUM(CASE WHEN Attrition = 'Yes' THEN 1 ELSE 0 END) AS AttritionCount,
    CAST(
        SUM(CASE WHEN Attrition = 'Yes' THEN 1 ELSE 0 END) * 100.0
        / COUNT(*) AS DECIMAL(5,1)
    ) AS AttritionRatePct
FROM TenureStaging
GROUP BY Department, TenureBucket
ORDER BY Department,
    CASE TenureBucket
        WHEN '0-2 yrs (New Hire)' THEN 1
        WHEN '3-5 yrs (Early Career)' THEN 2
        WHEN '6-10 yrs (Established)' THEN 3
        ELSE 4
    END;
GO
 
-- Voluntary/Recorded attrition distribution across tenure buckets by department
-- Note: Uses conditional aggregation (CASE inside SUM) to reshape tenure buckets into side-by-side columns.
SELECT
    Department,
    SUM(CASE WHEN TenureBucket = '0-2 yrs (New Hire)'
              AND Attrition = 'Yes' THEN 1 ELSE 0 END) AS Attr_0_2yrs,
    SUM(CASE WHEN TenureBucket = '3-5 yrs (Early Career)'
              AND Attrition = 'Yes' THEN 1 ELSE 0 END) AS Attr_3_5yrs,
    SUM(CASE WHEN TenureBucket = '6-10 yrs (Established)'
              AND Attrition = 'Yes' THEN 1 ELSE 0 END) AS Attr_6_10yrs,
    SUM(CASE WHEN TenureBucket = '10+ yrs (Veteran)'
              AND Attrition = 'Yes' THEN 1 ELSE 0 END) AS Attr_10plus_yrs
FROM TenureStaging
GROUP BY Department;
GO

-- Compare each employee's monthly income to peers in the same department, job role, and job level
-- Note: Uses window functions for peer average, median (PERCENTILE_CONT), percentile rank, and +/-15% pay band flags.
SELECT
    EmployeeNumber,
    Department,
    JobRole,
    JobLevel,
    Gender,
    MonthlyIncome,
 
    AVG(MonthlyIncome) OVER (
        PARTITION BY Department, JobRole, JobLevel
    ) AS PeerAvgIncome,
   
    PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY MonthlyIncome) OVER (
        PARTITION BY Department, JobRole, JobLevel
    ) AS PeerMedianIncome,
 
    ROUND(
        PERCENT_RANK() OVER (
            PARTITION BY Department, JobRole, JobLevel
            ORDER BY MonthlyIncome) * 100, 1
    ) AS IncomePercentileInPeerGroup,
 
    MonthlyIncome - AVG(MonthlyIncome) OVER (
        PARTITION BY Department, JobRole, JobLevel) AS GapVsPeerAvg,
    CASE
        WHEN MonthlyIncome < 0.85 * AVG(MonthlyIncome) OVER (
                PARTITION BY Department, JobRole, JobLevel
             ) THEN 'Below Peer Band (<85%)'
        WHEN MonthlyIncome > 1.15 * AVG(MonthlyIncome) OVER (
                PARTITION BY Department, JobRole, JobLevel
             ) THEN 'Above Peer Band (>115%)'
        ELSE 'Within Peer Band'
    END AS PayBandFlag
FROM dbo.HR_Employee_Attrition
ORDER BY Department, JobRole, JobLevel, MonthlyIncome;

-- Average monthly income and percentage pay gap between male and female employees by job role
-- Note: Uses NULLIF to avoid division by zero when a role has zero male or zero female headcount.
SELECT
    JobRole,
    COUNT(CASE WHEN Gender = 'Male' THEN 1 END) AS MaleCount,
    COUNT(CASE WHEN Gender = 'Female' THEN 1 END) AS FemaleCount,
    AVG(CASE WHEN Gender = 'Male'   THEN MonthlyIncome END) AS AvgIncome_Male,
    AVG(CASE WHEN Gender = 'Female' THEN MonthlyIncome END) AS AvgIncome_Female,
    ROUND(
        (AVG(CASE WHEN Gender = 'Male' THEN MonthlyIncome END)
       - AVG(CASE WHEN Gender = 'Female' THEN MonthlyIncome END))
        / NULLIF(
            CAST(AVG(CASE WHEN Gender = 'Male'
                          THEN MonthlyIncome END) AS DECIMAL(10,2)), 0 ) * 100,
        1) AS PayGapPct_MaleVsFemale
FROM dbo.HR_Employee_Attrition
GROUP BY JobRole
ORDER BY JobRole;
 
-- Compare each employee's promotion pace and stagnation rank against their department's benchmark
-- Note: Combines CTEs for individual promotion velocity and department-level average years since last promotion
WITH PromotionMetrics AS (
    SELECT
        EmployeeNumber,
        Department,
        JobRole,
        JobLevel,
        YearsAtCompany,
        YearsSinceLastPromotion,
 
        CAST(YearsAtCompany AS DECIMAL(5,2))
            / NULLIF(JobLevel, 0) AS YearsPerJobLevel,
 
        RANK() OVER (
            PARTITION BY Department
            ORDER BY YearsSinceLastPromotion DESC
        ) AS StagnationRankInDept
    FROM dbo.HR_Employee_Attrition
),
DeptBenchmark AS (
 
    SELECT
        Department,
        AVG(YearsSinceLastPromotion) AS DeptAvgYearsSincePromotion
    FROM dbo.HR_Employee_Attrition
    GROUP BY Department
)
SELECT
    pm.EmployeeNumber,
    pm.Department,
    pm.JobRole,
    pm.JobLevel,
    pm.YearsAtCompany,
    pm.YearsSinceLastPromotion,
    pm.YearsPerJobLevel,
    db.DeptAvgYearsSincePromotion,
    pm.YearsSinceLastPromotion - db.DeptAvgYearsSincePromotion
                                                          AS VsDeptBenchmark,
    pm.StagnationRankInDept
FROM PromotionMetrics pm
JOIN DeptBenchmark db
    ON pm.Department = db.Department
ORDER BY pm.Department, pm.StagnationRankInDept;


-- ============================================================================
-- SECTION 4: REPORTING VIEWS FOR BI TOOLS
-- ============================================================================

-- Employee tenure buckets
CREATE OR ALTER VIEW dbo.vw_AttritionByTenure
AS
SELECT
    EmployeeNumber,
    Department,
    JobRole,
    Gender,
    Attrition,
    MonthlyIncome,
    JobLevel,
    YearsAtCompany,
    YearsSinceLastPromotion,
    TotalWorkingYears,
    OverTime,
    JobSatisfaction,
    WorkLifeBalance,

    CASE
        WHEN YearsAtCompany <= 2 THEN '0-2 yrs (New Hire)'
        WHEN YearsAtCompany <= 5 THEN '3-5 yrs (Early Career)'
        WHEN YearsAtCompany <= 10 THEN '6-10 yrs (Established)'
        ELSE '11+ yrs (Veteran)'
    END AS TenureBucket,

    CASE
        WHEN YearsAtCompany <= 2 THEN 1
        WHEN YearsAtCompany <= 5 THEN 2
        WHEN YearsAtCompany <= 10 THEN 3
        ELSE 4
    END AS TenureBucketSort

FROM dbo.HR_Employee_Attrition;
GO

-- Pre-aggregated department and tenure-bucket attrition rates
CREATE OR ALTER VIEW dbo.vw_AttritionDepartmentTenure
AS
SELECT
    Department,
    TenureBucket,
    TenureBucketSort,
    COUNT(*) AS HeadCount,
    SUM(CASE WHEN Attrition = 'Yes' THEN 1 ELSE 0
        END
    ) AS AttritionCount,
    CAST(SUM(CASE WHEN Attrition = 'Yes' THEN 1 ELSE 0
            END
        ) * 100.0 / COUNT(*) AS DECIMAL(5,1)
    ) AS AttritionRatePct

FROM dbo.vw_AttritionByTenure
GROUP BY
    Department,
    TenureBucket,
    TenureBucketSort;
GO

-- Individual peer pay equity metrics and pay-band flags
CREATE OR ALTER VIEW dbo.vw_CompensationEquity
AS
SELECT
    EmployeeNumber,
    Department,
    JobRole,
    JobLevel,
    Gender,
    MonthlyIncome,

    AVG(MonthlyIncome) OVER (
        PARTITION BY Department, JobRole, JobLevel
    ) AS PeerAvgIncome,

    PERCENTILE_CONT(0.5)
        WITHIN GROUP (ORDER BY MonthlyIncome)
        OVER (
            PARTITION BY Department, JobRole, JobLevel
        ) AS PeerMedianIncome,

    ROUND(
        PERCENT_RANK() OVER (
            PARTITION BY Department, JobRole, JobLevel
            ORDER BY MonthlyIncome
        ) * 100,
        1
    ) AS IncomePercentileInPeerGroup,

    MonthlyIncome
        - AVG(MonthlyIncome) OVER (
            PARTITION BY Department, JobRole, JobLevel
        ) AS GapVsPeerAvg,

    CASE
        WHEN MonthlyIncome <
             0.85 * AVG(MonthlyIncome) OVER (
                 PARTITION BY Department, JobRole, JobLevel
             )
            THEN 'Below Peer Band (<85%)'

        WHEN MonthlyIncome >
             1.15 * AVG(MonthlyIncome) OVER (
                 PARTITION BY Department, JobRole, JobLevel
             )
            THEN 'Above Peer Band (>115%)'

        ELSE 'Within Peer Band'
    END AS PayBandFlag

FROM dbo.HR_Employee_Attrition;
GO

-- Role-level gender pay gaps
CREATE OR ALTER VIEW dbo.vw_GenderPayGap
AS
SELECT
    JobRole,
    COUNT(CASE WHEN Gender = 'Male' THEN 1 END) AS MaleCount,
    COUNT(CASE WHEN Gender = 'Female' THEN 1 END) AS FemaleCount,
    AVG(CASE WHEN Gender = 'Male'   THEN MonthlyIncome END) AS AvgIncome_Male,
    AVG(CASE WHEN Gender = 'Female' THEN MonthlyIncome END) AS AvgIncome_Female,
    ROUND(
        (AVG(CASE WHEN Gender = 'Male' THEN MonthlyIncome END)
       - AVG(CASE WHEN Gender = 'Female' THEN MonthlyIncome END))
        / NULLIF(
            CAST(AVG(CASE WHEN Gender = 'Male'
                          THEN MonthlyIncome END) AS DECIMAL(10,2)), 0 ) * 100,
        1) AS PayGapPct_MaleVsFemale
FROM dbo.HR_Employee_Attrition
GROUP BY JobRole;
GO

-- Promotion pace and department stagnation benchmarks
CREATE OR ALTER VIEW dbo.vw_PromotionVelocity
AS
WITH PromotionMetrics AS
(
    SELECT
        EmployeeNumber,
        Department,
        JobRole,
        JobLevel,
        YearsAtCompany,
        YearsSinceLastPromotion,
 
        CAST(YearsAtCompany AS DECIMAL(5,2))
            / NULLIF(JobLevel, 0) AS YearsPerJobLevel,
 
        RANK() OVER (
            PARTITION BY Department
            ORDER BY YearsSinceLastPromotion DESC
        ) AS StagnationRankInDept
    FROM dbo.HR_Employee_Attrition
),
DeptBenchmark AS (
 
    SELECT
        Department,
        AVG(YearsSinceLastPromotion) AS DeptAvgYearsSincePromotion
    FROM dbo.HR_Employee_Attrition
    GROUP BY Department
)
SELECT
    pm.EmployeeNumber,
    pm.Department,
    pm.JobRole,
    pm.JobLevel,
    pm.YearsAtCompany,
    pm.YearsSinceLastPromotion,
    pm.YearsPerJobLevel,
    db.DeptAvgYearsSincePromotion,
    pm.YearsSinceLastPromotion - db.DeptAvgYearsSincePromotion
                                                          AS VsDeptBenchmark,
    pm.StagnationRankInDept
FROM PromotionMetrics pm
JOIN DeptBenchmark db
    ON pm.Department = db.Department;
GO
