/* ============================================================================
 * Script Purpose: Creates the PizzaSalesDW schema, validates and cleans order
 *                 and inventory records, runs revenue/recipe/shift analyses,
 *                 and exposes BI reporting views and a date-range procedure.
 * Author & Date:  Chooladeva Piyasiri | Updated: December 27, 2026
 * Dependencies:   Raw Pizza Sales CSV/staging data loaded into source tables
 *                 (run sections in order: Setup -> Cleaning -> Analysis ->
 *                 Views & Procedures).
 * SQL Dialect:    Microsoft SQL Server (T-SQL)
 * ============================================================================ */

-- ============================================================================
-- SECTION 1: DATABASE, TABLES, CONSTRAINTS & INDEXES
-- ============================================================================

-- Drop existing views and tables in dependency order to allow the script
-- to be executed again without object conflicts.
DROP PROCEDURE IF EXISTS dbo.usp_get_staff_cost_by_date_range;
DROP VIEW IF EXISTS dbo.vw_staff_cost_analysis;
DROP VIEW IF EXISTS dbo.vw_inventory_analysis;
DROP VIEW IF EXISTS dbo.vw_stock_ingredient_cost;
DROP VIEW IF EXISTS dbo.vw_order_overview;
DROP TABLE IF EXISTS dbo.orders;
DROP TABLE IF EXISTS dbo.rotations;
DROP TABLE IF EXISTS dbo.staff;
DROP TABLE IF EXISTS dbo.shifts;
DROP TABLE IF EXISTS dbo.recipe;
DROP TABLE IF EXISTS dbo.inventory;
DROP TABLE IF EXISTS dbo.items;
DROP TABLE IF EXISTS dbo.ingredients;
DROP TABLE IF EXISTS dbo.address;
DROP TABLE IF EXISTS dbo.customers;
GO

IF DB_ID(N'pizza_sales_dw') IS NULL
BEGIN
    CREATE DATABASE PizzaSalesDW;
END
GO

USE PizzaSalesDW;
GO

-- CORE TABLES AND RELATIONSHIPS

-- Customers
CREATE TABLE Customers (
    customer_id INT PRIMARY KEY,
    customer_first_name  NVARCHAR(100) NOT NULL,
    customer_last_name NVARCHAR(100) NOT NULL
);

-- Address
CREATE TABLE Address (
    address_id INT PRIMARY KEY,
    delivery_address1 NVARCHAR(100) NOT NULL,
    delivery_address2 NVARCHAR(100),
    delivery_city NVARCHAR(50),
    delivery_zipcode NVARCHAR(50)
);

-- Ingredients
CREATE TABLE Ingredients (
    ing_id NVARCHAR(20) PRIMARY KEY,
    ing_name NVARCHAR(100) NOT NULL,
    ing_weight INT,
    ing_measurements NVARCHAR(50),
    ing_price DECIMAL(10,2)
);

-- Items
CREATE TABLE Items (
    item_id NVARCHAR(20) PRIMARY KEY,
    item_sku NVARCHAR(100),
    item_name NVARCHAR(100) NOT NULL,
    item_category NVARCHAR(50),
    item_size NVARCHAR(50),
    item_price DECIMAL(10,2) NOT NULL
);

-- Inventory
CREATE TABLE Inventory (
    inv_id INT PRIMARY KEY,
    item_id NVARCHAR(20) NOT NULL,
    quantity INT,
    FOREIGN KEY (item_id) REFERENCES Ingredients(ing_id)
);

-- Recipe
CREATE TABLE Recipe (
    row_id INT PRIMARY KEY,
    recipe_id NVARCHAR(50),
    ing_id NVARCHAR(20),
    quantity DECIMAL(10,2),
    FOREIGN KEY (ing_id) REFERENCES Ingredients(ing_id)
);

-- Shifts
CREATE TABLE Shifts (
    shift_id NVARCHAR(50) PRIMARY KEY,
    day_of_the_week NVARCHAR(10),
    start_time TIME,
    end_time TIME
);

-- Staff
CREATE TABLE Staff (
    staff_id NVARCHAR(50) PRIMARY KEY,
    first_name  NVARCHAR(50) NOT NULL,
    last_name NVARCHAR(50) NOT NULL,
    position NVARCHAR(50),
    hourly_rate DECIMAL(10,2)
);

-- Rotations
CREATE TABLE Rotations (
    row_id INT PRIMARY KEY,
    rota_id NVARCHAR(50),
    rotation_date DATE,
    shift_id NVARCHAR(50),
    staff_id NVARCHAR(50),
    FOREIGN KEY (shift_id) REFERENCES Shifts(shift_id),
    FOREIGN KEY (staff_id) REFERENCES Staff(staff_id)
);

-- Orders
CREATE TABLE Orders (
    row_id INT PRIMARY KEY,
    order_id NVARCHAR(50) NOT NULL,
    cust_id INT NOT NULL,
    created_date DATE,
    created_at TIME NOT NULL,
    item_id NVARCHAR(255) NOT NULL,
    quantity INT,
    delivery BIT NOT NULL,
    add_id INT,
    FOREIGN KEY (cust_id) REFERENCES Customers(customer_id),
    FOREIGN KEY (item_id) REFERENCES Items(item_id),
    FOREIGN KEY (add_id) REFERENCES Address(address_id)
);

-- ============================================================================
-- SECTION 2: ORDER OVERVIEW VIEW
-- ============================================================================

-- Provide a joined reporting dataset containing order, customer,
-- menu item, and delivery address information.
CREATE OR ALTER VIEW dbo.query_overview1
AS
SELECT
    a.delivery_address1,
    a.delivery_address2,
    a.delivery_city,
    a.delivery_zipcode,

    o.order_id,
    o.quantity,
    o.delivery,

    c.customer_id,
    c.customer_first_name,
    c.customer_last_name,

    CAST(o.created_at AS TIME) AS created_time,

    i.item_name,
    i.item_category,
    i.item_price
FROM Orders o
LEFT JOIN Items i       ON o.item_id = i.item_id
LEFT JOIN Address a     ON o.add_id = a.address_id
LEFT JOIN Customers c   ON o.cust_id = c.customer_id;
GO

-- Preview the combined order, customer, item, and delivery information.
SELECT * 
FROM dbo.query_overview1;
GO

-- ============================================================================
-- SECTION 3: RECIPE-BASED INGREDIENT COST VIEW
-- ============================================================================

-- Estimate ingredient usage and ingredient cost from sales volumes
-- and recipe quantities for each menu item and ingredient.
CREATE OR ALTER VIEW stock1 
AS
SELECT
    sub1.item_name,
    sub1.ing_id,
    sub1.item_category,
    sub1.item_size,
    sub1.ing_name,
    sub1.ing_weight,
    sub1.ing_price,
    sub1.order_quantity,
    sub1.recipe_quantity,

    -- Estimated ingredient weight required for the recorded sales volume.
    sub1.order_quantity * sub1.recipe_quantity AS ordered_weight,

    -- Cost per unit of ingredient weight, guarded against a zero weight.
    CASE 
        WHEN sub1.ing_weight = 0 THEN 0
        ELSE sub1.ing_price / sub1.ing_weight
    END AS unit_cost,

    -- Estimated ingredient cost for the quantity used in sold menu items.
    (sub1.order_quantity * sub1.recipe_quantity) *
    CASE 
        WHEN sub1.ing_weight = 0 THEN 0
        ELSE sub1.ing_price / sub1.ing_weight
    END AS ingredient_cost

FROM (

    -- Aggregate sold quantities by menu item and recipe ingredient.
    SELECT 
        o.item_id,
        i.item_sku,
        i.item_name,
        r.ing_id,
        i.item_category,
        i.item_size,
        ing.ing_name,
        r.quantity AS recipe_quantity,
        SUM(o.quantity) AS order_quantity,
        ing.ing_weight,
        ing.ing_price
    FROM Orders o
    LEFT JOIN Items i ON o.item_id = i.item_id
    LEFT JOIN Recipe r ON i.item_sku = r.recipe_id
    LEFT JOIN Ingredients ing ON ing.ing_id = r.ing_id
    GROUP BY 
        o.item_id,
        i.item_sku,
        i.item_name,
        i.item_category,
        i.item_size,
        r.quantity,
        r.ing_id,
        ing.ing_name,
        ing.ing_weight,
        ing.ing_price
) sub1;
GO

-- Review estimated ingredient quantities and costs by menu item.
SELECT * 
FROM stock1;
GO

-- ============================================================================
-- SECTION 4: INVENTORY USAGE AND REMAINING STOCK VIEW
-- ============================================================================

-- Compare estimated ingredient usage from sales with recorded
-- inventory quantities to calculate remaining ingredient weight.
CREATE OR ALTER VIEW query_inventory1 
AS
SELECT 
    sub2.ing_name,
    sub2.ordered_weight,
    ing.ing_weight,
    inv.quantity,

    -- Convert the recorded inventory quantity into total ingredient weight.
    ing.ing_weight * inv.quantity AS total_inv_weight,

    -- Estimate remaining stock after subtracting ingredient usage.
    (ing.ing_weight * inv.quantity) - sub2.ordered_weight AS remaining_weight

FROM (

    -- Sum estimated ingredient usage across all menu items.
    SELECT
        ing_id,
        ing_name,
        SUM(ordered_weight) AS ordered_weight
    FROM stock1
    GROUP BY ing_name, ing_id
) sub2

LEFT JOIN Inventory inv ON inv.item_id = sub2.ing_id
LEFT JOIN Ingredients ing ON ing.ing_id = sub2.ing_id;
GO

-- Review estimated usage, recorded inventory, and remaining ingredient weight.  
SELECT * 
FROM query_inventory1;
GO

-- ============================================================================
-- SECTION 5: STAFF SHIFT COST VIEW
-- ============================================================================

-- Calculate scheduled working hours and estimated labour cost for
-- each staff member assigned to a shift on a specific date.
CREATE OR ALTER VIEW query_staff1 
AS
SELECT
    rota.rotation_date,
    sta.first_name,
    sta.last_name,
    sta.hourly_rate,
    sta.position,
    shi.day_of_the_week,
    CONVERT(TIME, shi.start_time) AS shi_start_time,
    CONVERT(TIME, shi.end_time) AS shi_end_time,

    -- Calculate shift duration in hours. If the end time is earlier than the
    -- start time, treat the shift as ending on the following calendar day.
    CASE 
        WHEN shi.end_time < shi.start_time
        THEN DATEDIFF(MINUTE, shi.start_time, DATEADD(DAY, 1, shi.end_time))
        ELSE DATEDIFF(MINUTE, shi.start_time, shi.end_time)
    END / 60.0 AS hours_in_shifts,

    -- Calculate labour cost using shift hours multiplied by the hourly rate.
    (
        CASE 
            WHEN shi.end_time < shi.start_time
            THEN DATEDIFF(MINUTE, shi.start_time, DATEADD(DAY, 1, shi.end_time))
            ELSE DATEDIFF(MINUTE, shi.start_time, shi.end_time)
        END / 60.0
    ) * sta.hourly_rate AS staff_cost

FROM Rotations rota
LEFT JOIN Staff sta ON sta.staff_id = rota.staff_id
LEFT JOIN Shifts shi ON shi.shift_id = rota.shift_id;
GO

-- Review staff shift hours and estimated labour costs.
SELECT * 
FROM query_staff1;
GO
