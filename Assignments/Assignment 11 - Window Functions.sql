-- ============================================================
--  ASSIGNMENT 11 — Window Functions
--  Database : BikeStores (SQL Server)
--  Topics   : OVER(), PARTITION BY, ROW_NUMBER, RANK,
--             DENSE_RANK, LAG, LEAD, running totals,
--             window functions with CTEs
-- ============================================================

-- ============================================================
--  Question 1 — Aggregate as a Window Function
-- ============================================================

-- Part a:
SELECT
    product_name,
    list_price,
    AVG(list_price) OVER () AS overall_avg
FROM production.products;

-- Part b:
SELECT
    product_name,
    list_price,
    AVG(list_price) OVER () AS overall_avg,
    list_price - AVG(list_price) OVER () AS price_difference
FROM production.products;

-- Part c (answer as a comment):
-- GROUP BY produces one row for each group and combines rows into
-- summary results. AVG(...) OVER () calculates the overall average
-- but keeps every original product row, so each product can be
-- compared with the same average.


-- ============================================================
--  Question 2 — PARTITION BY
-- ============================================================

-- Part a:
SELECT
    product_name,
    category_id,
    list_price,
    ROUND(AVG(list_price) OVER (PARTITION BY category_id), 2)
        AS category_avg_price
FROM production.products;

-- Part b:
SELECT
    product_name,
    brand_id,
    list_price,
    MAX(list_price) OVER (PARTITION BY brand_id) AS brand_max_price
FROM production.products;

-- Part c:
SELECT
    order_id,
    item_id,
    product_id,
    quantity,
    SUM(quantity) OVER (PARTITION BY order_id) AS order_total_qty
FROM sales.order_items;


-- ============================================================
--  Question 3 — ROW_NUMBER
-- ============================================================

-- Part a:
SELECT
    ROW_NUMBER() OVER (ORDER BY last_name, first_name) AS row_num,
    first_name,
    last_name,
    city
FROM sales.customers;

-- Part b:
SELECT
    ROW_NUMBER() OVER (PARTITION BY city ORDER BY first_name, last_name)
        AS row_num,
    first_name,
    last_name,
    city
FROM sales.customers;

-- Part c:
SELECT
    category_id,
    product_name,
    list_price,
    ROW_NUMBER() OVER (
        PARTITION BY category_id
        ORDER BY list_price DESC, product_name
    ) AS row_num
FROM production.products;


-- ============================================================
--  Question 4 — Top N per Group
-- ============================================================

-- Part a:
WITH RankedProducts AS (
    SELECT
        category_id,
        product_name,
        list_price,
        ROW_NUMBER() OVER (
            PARTITION BY category_id
            ORDER BY list_price DESC, product_id
        ) AS row_num
    FROM production.products
)
SELECT
    category_id,
    product_name,
    list_price
FROM RankedProducts
WHERE row_num <= 3
ORDER BY category_id, list_price DESC;

-- Part b:
WITH RankedOrders AS (
    SELECT
        customer_id,
        order_id,
        order_date,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY order_date DESC, order_id DESC
        ) AS row_num
    FROM sales.orders
)
SELECT
    customer_id,
    order_id,
    order_date
FROM RankedOrders
WHERE row_num = 1
ORDER BY customer_id;


-- ============================================================
--  Question 5 — RANK vs DENSE_RANK
-- ============================================================

-- Part a:
SELECT
    product_name,
    list_price,
    RANK() OVER (ORDER BY list_price DESC) AS price_rank,
    DENSE_RANK() OVER (ORDER BY list_price DESC) AS dense_price_rank
FROM production.products
ORDER BY list_price DESC, product_name;

-- Part b:
SELECT
    product_name,
    brand_id,
    list_price,
    RANK() OVER (
        PARTITION BY brand_id ORDER BY list_price DESC
    ) AS price_rank,
    DENSE_RANK() OVER (
        PARTITION BY brand_id ORDER BY list_price DESC
    ) AS dense_price_rank
FROM production.products
ORDER BY brand_id, list_price DESC, product_name;

-- Part c (answer as a comment):
-- RANK() gives tied rows the same rank and leaves a gap after the tie.
-- DENSE_RANK() gives tied rows the same rank but does not leave a gap.
-- Example in the result: if two products have the highest same price,
-- both have rank 1; the next lower-priced product has RANK 3 but
-- DENSE_RANK 2. Look at the first repeated list_price in Part (a)
-- to see this tie directly in the result.


-- ============================================================
--  Question 6 — Ranking with Aggregates
-- ============================================================

-- Aggregate each customer's sales first, then rank those totals.
WITH CustomerSpending AS (
    SELECT
        o.customer_id,
        SUM(oi.quantity * oi.list_price * (1 - oi.discount)) AS total_spent
    FROM sales.orders AS o
    INNER JOIN sales.order_items AS oi
        ON o.order_id = oi.order_id
    GROUP BY o.customer_id
)
SELECT
    customer_id,
    total_spent,
    DENSE_RANK() OVER (ORDER BY total_spent DESC) AS spend_rank
FROM CustomerSpending
ORDER BY spend_rank, customer_id;


-- ============================================================
--  Question 7 — LAG
-- ============================================================

-- Monthly net sales for Electra in 2018.
-- The month list ensures all 12 months appear; months without
-- sales are shown as 0.00.
WITH Months AS (
    SELECT 1 AS month_num UNION ALL SELECT 2 UNION ALL SELECT 3
    UNION ALL SELECT 4 UNION ALL SELECT 5 UNION ALL SELECT 6
    UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9
    UNION ALL SELECT 10 UNION ALL SELECT 11 UNION ALL SELECT 12
),
MonthlySales AS (
    SELECT
        MONTH(o.order_date) AS month_num,
        SUM(oi.quantity * oi.list_price * (1 - oi.discount)) AS net_sales
    FROM sales.orders AS o
    INNER JOIN sales.order_items AS oi
        ON o.order_id = oi.order_id
    INNER JOIN production.products AS p
        ON oi.product_id = p.product_id
    INNER JOIN production.brands AS b
        ON p.brand_id = b.brand_id
    WHERE b.brand_name = 'Electra'
      AND o.order_date >= '2018-01-01'
      AND o.order_date <  '2019-01-01'
    GROUP BY MONTH(o.order_date)
),
SalesByMonth AS (
    SELECT
        m.month_num,
        COALESCE(ms.net_sales, 0) AS net_sales
    FROM Months AS m
    LEFT JOIN MonthlySales AS ms
        ON m.month_num = ms.month_num
),
SalesWithPrevious AS (
    SELECT
        month_num,
        net_sales,
        LAG(net_sales) OVER (ORDER BY month_num) AS previous_month_sales
    FROM SalesByMonth
)
SELECT
    DATENAME(MONTH, DATEFROMPARTS(2018, month_num, 1)) AS [month],
    net_sales,
    previous_month_sales,
    CASE
        WHEN previous_month_sales IS NULL
          OR previous_month_sales = 0 THEN NULL
        ELSE (net_sales - previous_month_sales) * 100.0
             / previous_month_sales
    END AS percentage_change
FROM SalesWithPrevious
ORDER BY month_num;


-- ============================================================
--  Question 8 — LEAD
-- ============================================================

-- Part a:
SELECT
    customer_id,
    order_id,
    order_date,
    LEAD(order_date) OVER (
        PARTITION BY customer_id
        ORDER BY order_date, order_id
    ) AS next_order_date
FROM sales.orders
ORDER BY customer_id, order_date, order_id;

-- Part b:
WITH OrdersWithNext AS (
    SELECT
        customer_id,
        order_id,
        order_date,
        LEAD(order_date) OVER (
            PARTITION BY customer_id
            ORDER BY order_date, order_id
        ) AS next_order_date
    FROM sales.orders
)
SELECT
    customer_id,
    order_id,
    order_date,
    next_order_date,
    DATEDIFF(DAY, order_date, next_order_date) AS days_to_next_order
FROM OrdersWithNext
ORDER BY customer_id, order_date, order_id;

-- Part c:
SELECT
    customer_id,
    order_id,
    order_date,
    LEAD(order_date, 1, CAST('2099-12-31' AS date)) OVER (
        PARTITION BY customer_id
        ORDER BY order_date, order_id
    ) AS next_order_date
FROM sales.orders
ORDER BY customer_id, order_date, order_id;


-- ============================================================
--  Question 9 — Running Total
-- ============================================================

-- Part a:
WITH OrderValues AS (
    SELECT
        o.order_id,
        o.order_date,
        SUM(oi.quantity * oi.list_price * (1 - oi.discount)) AS order_value
    FROM sales.orders AS o
    INNER JOIN sales.order_items AS oi
        ON o.order_id = oi.order_id
    GROUP BY o.order_id, o.order_date
)
SELECT
    order_id,
    order_date,
    order_value,
    SUM(order_value) OVER (
        ORDER BY order_date, order_id
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_total
FROM OrderValues
ORDER BY order_date, order_id;

-- Part b:
WITH OrderValues AS (
    SELECT
        o.store_id,
        o.order_id,
        o.order_date,
        SUM(oi.quantity * oi.list_price * (1 - oi.discount)) AS order_value
    FROM sales.orders AS o
    INNER JOIN sales.order_items AS oi
        ON o.order_id = oi.order_id
    GROUP BY o.store_id, o.order_id, o.order_date
)
SELECT
    store_id,
    order_id,
    order_date,
    order_value,
    SUM(order_value) OVER (
        PARTITION BY store_id
        ORDER BY order_date, order_id
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_total
FROM OrderValues
ORDER BY store_id, order_date, order_id;


-- ============================================================
--  Question 10 — Challenge
--  One row for each month in 2017.
-- ============================================================

WITH Months AS (
    SELECT 1 AS month_num UNION ALL SELECT 2 UNION ALL SELECT 3
    UNION ALL SELECT 4 UNION ALL SELECT 5 UNION ALL SELECT 6
    UNION ALL SELECT 7 UNION ALL SELECT 8 UNION ALL SELECT 9
    UNION ALL SELECT 10 UNION ALL SELECT 11 UNION ALL SELECT 12
),
MonthlyTotals AS (
    SELECT
        MONTH(o.order_date) AS month_num,
        SUM(oi.quantity * oi.list_price * (1 - oi.discount)) AS total_sales
    FROM sales.orders AS o
    INNER JOIN sales.order_items AS oi
        ON o.order_id = oi.order_id
    WHERE o.order_date >= '2017-01-01'
      AND o.order_date <  '2018-01-01'
    GROUP BY MONTH(o.order_date)
),
SalesByMonth AS (
    SELECT
        m.month_num,
        COALESCE(mt.total_sales, 0) AS total_sales
    FROM Months AS m
    LEFT JOIN MonthlyTotals AS mt
        ON m.month_num = mt.month_num
),
MonthlyWindow AS (
    SELECT
        month_num,
        total_sales,
        LAG(total_sales) OVER (ORDER BY month_num) AS previous_month_sales,
        RANK() OVER (ORDER BY total_sales DESC) AS sales_rank
    FROM SalesByMonth
)
SELECT
    DATENAME(MONTH, DATEFROMPARTS(2017, month_num, 1)) AS [month],
    total_sales,
    previous_month_sales,
    CASE
        WHEN previous_month_sales IS NULL
          OR previous_month_sales = 0 THEN NULL
        ELSE (total_sales - previous_month_sales) * 100.0
             / previous_month_sales
    END AS sales_change,
    sales_rank
FROM MonthlyWindow
ORDER BY month_num;
