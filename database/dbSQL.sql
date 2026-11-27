-- =====================================================================
-- CS 5200 Phase 4 - Group 5 - Online Shopping System
-- dbSQL.sql : queries Q1, Q5, Q13, Q14, Q15, Q17, Q18 from the Phase 3
--             relational algebra (Step 7), with expected output
--
-- Usage : mysql -u group5 -p --table shopping < dbSQL.sql
--         (run on a fresh load: dbDROP.sql, dbDDL.sql, dbDML.sql)
-- The expected output below is the exact result for dbDML.sql, obtained
-- with the mysql client on MySQL 8.0.46 (default SQL mode, including
-- ONLY_FULL_GROUP_BY). Every query has a total ORDER BY so the row
-- order is deterministic.
--
-- Rubric coverage
--   Joins of more than two relations : Q5, Q13, Q14, Q15, Q17, Q18
--   GROUP BY + HAVING + ORDER BY     : Q17, Q18
--   Subquery / derived table / CTE   : Q13, Q14 (derived tables),
--                                      Q15 (NOT EXISTS), Q18 (CTE)
-- "Sold" / "purchased" means appearing in a non-cancelled order, as in
-- Phase 3; amounts always use ORDER_ITEM.unit_price (purchase-time
-- price), never the current PRODUCT.price.
-- =====================================================================

-- Fixed test parameters (the ":name" inputs of the relational algebra)
SET @customer_id := 1;                                    -- Q5
SET @start_date  := CAST('2026-10-01 00:00:00' AS DATETIME); -- Q13
SET @end_date    := CAST('2026-10-31 23:59:59' AS DATETIME); -- Q13


-- ---------------------------------------------------------------------
-- Q1. Which products are currently available for purchase in each
--     active store?
--     A product is available when it is active and has stock > 0, and
--     its store is active.
-- RA: S <- pi store_id, store_name (sigma status='active' (STORE))
--     P <- pi product_id, store_id, product_name, price, stock_quantity
--          (sigma status='active' AND stock_quantity>0 (PRODUCT))
--     RESULT <- S * P
-- ---------------------------------------------------------------------
SELECT s.store_id, s.store_name, p.product_id, p.product_name, p.price, p.stock_quantity
FROM STORE s
JOIN PRODUCT p ON p.store_id = s.store_id
WHERE s.status = 'active'
  AND p.status = 'active'
  AND p.stock_quantity > 0
ORDER BY s.store_id, p.product_id;

-- Expected output:
-- +----------+----------------+------------+---------------------+-------+----------------+
-- | store_id | store_name     | product_id | product_name        | price | stock_quantity |
-- +----------+----------------+------------+---------------------+-------+----------------+
-- |        1 | TechHub        |          1 | Wireless Mouse      | 25.00 |             40 |
-- |        1 | TechHub        |          2 | Mechanical Keyboard | 89.00 |              3 |
-- |        2 | GadgetGarage   |          4 | Bluetooth Speaker   | 55.00 |             12 |
-- |        3 | BookNook       |          5 | SQL Fundamentals    | 42.00 |             25 |
-- |        3 | BookNook       |          6 | Data Modeling Guide | 52.00 |              6 |
-- |        4 | HomeEssentials |          7 | Ceramic Mug Set     | 30.00 |             15 |
-- |        5 | SportZone      |          9 | Yoga Mat            | 28.00 |             20 |
-- +----------+----------------+------------+---------------------+-------+----------------+
-- End expected output


-- ---------------------------------------------------------------------
-- Q5. Which products are in a customer's cart, what quantity was
--     selected, and which store lists each product?
--     Parameter: @customer_id = 1 (the customer's CURRENT cart only).
-- RA: CC <- pi current_cart_id (sigma user_id=:customer_id (CUSTOMER))
--     ITEMS <- CART_ITEM join[cart_id=current_cart_id] CC
--     RESULT <- pi product_id, product_name, quantity, store_id, store_name
--               (ITEMS * P * S)
-- ---------------------------------------------------------------------
SELECT p.product_id, p.product_name, ci.quantity, s.store_id, s.store_name
FROM CUSTOMER c
JOIN CART_ITEM ci ON ci.cart_id = c.current_cart_id
JOIN PRODUCT p    ON p.product_id = ci.product_id
JOIN STORE s      ON s.store_id = p.store_id
WHERE c.user_id = @customer_id
ORDER BY s.store_id, p.product_id;

-- Expected output:
-- +------------+------------------+----------+----------+------------+
-- | product_id | product_name     | quantity | store_id | store_name |
-- +------------+------------------+----------+----------+------------+
-- |          1 | Wireless Mouse   |        1 |        1 | TechHub    |
-- |          5 | SQL Fundamentals |        2 |        3 | BookNook   |
-- |          9 | Yoga Mat         |        1 |        5 | SportZone  |
-- +------------+------------------+----------+----------+------------+
-- End expected output


-- ---------------------------------------------------------------------
-- Q13. What is the total sales amount for each store during a
--      specified date range?
--      Parameters: @start_date = 2026-10-01 00:00:00,
--                  @end_date   = 2026-10-31 23:59:59 (both inclusive).
--      Non-cancelled orders only; amount = quantity * unit_price.
--      Every store is listed; a store with no sales in the range has
--      total_sales = NULL (left outer join, as in the relational algebra).
-- RA: O <- pi order_id, store_id (sigma order_date>=:start_date AND
--          order_date<=:end_date AND status<>'Cancelled' (ORDER))
--     LINE <- pi order_id, product_id, store_id, quantity*unit_price
--             (O * ORDER_ITEM)
--     SALES(store_id, total_sales) <- store_id F SUM line_total (LINE)
--     RESULT <- pi store_id, store_name (STORE) LEFT OUTER JOIN SALES
-- ---------------------------------------------------------------------
SELECT s.store_id, s.store_name, sales.total_sales
FROM STORE s
LEFT JOIN (
    SELECT o.store_id, SUM(oi.quantity * oi.unit_price) AS total_sales
    FROM `ORDER` o
    JOIN ORDER_ITEM oi ON oi.order_id = o.order_id
    WHERE o.order_date >= @start_date
      AND o.order_date <= @end_date
      AND o.status <> 'Cancelled'
    GROUP BY o.store_id
) AS sales ON sales.store_id = s.store_id
ORDER BY s.store_id;

-- Expected output:
-- +----------+----------------+-------------+
-- | store_id | store_name     | total_sales |
-- +----------+----------------+-------------+
-- |        1 | TechHub        |       89.00 |
-- |        2 | GadgetGarage   |        NULL |
-- |        3 | BookNook       |      195.00 |
-- |        4 | HomeEssentials |       90.00 |
-- |        5 | SportZone      |        NULL |
-- |        6 | GreenGrocer    |        NULL |
-- |        7 | ToyTown        |        NULL |
-- +----------+----------------+-------------+
-- End expected output


-- ---------------------------------------------------------------------
-- Q14. How much has each customer spent across all delivered orders?
--      Delivered orders only; amount = quantity * unit_price. Every
--      customer (role 'customer') is listed; customers without a
--      delivered order have total_spent = NULL.
-- RA: OC <- pi order_id, customer_id (pi order_id, checkout_id
--           (sigma status='Delivered' (ORDER)) * CHECKOUT
--           * pi cart_id, customer_id (CART))
--     LINE <- pi order_id, product_id, customer_id, quantity*unit_price
--             (OC * ORDER_ITEM)
--     SPENT(customer_id, total_spent) <- customer_id F SUM line_total (LINE)
--     CUSTS(customer_id, name) <- pi user_id, name (sigma role='customer' (USER))
--     RESULT <- CUSTS LEFT OUTER JOIN SPENT
-- ---------------------------------------------------------------------
SELECT u.user_id AS customer_id, u.name, spent.total_spent
FROM `USER` u
LEFT JOIN (
    SELECT ca.customer_id, SUM(oi.quantity * oi.unit_price) AS total_spent
    FROM `ORDER` o
    JOIN CHECKOUT ch   ON ch.checkout_id = o.checkout_id
    JOIN CART ca       ON ca.cart_id = ch.cart_id
    JOIN ORDER_ITEM oi ON oi.order_id = o.order_id
    WHERE o.status = 'Delivered'
    GROUP BY ca.customer_id
) AS spent ON spent.customer_id = u.user_id
WHERE u.role = 'customer'
ORDER BY u.user_id;

-- Expected output:
-- +-------------+-------------+-------------+
-- | customer_id | name        | total_spent |
-- +-------------+-------------+-------------+
-- |           1 | Alice Chen  |      174.00 |
-- |           2 | Brian Lee   |       61.00 |
-- |           3 | Carmen Diaz |        NULL |
-- |           4 | David Kim   |        NULL |
-- |           5 | Emma Wong   |       90.00 |
-- |           6 | Farid Khan  |        NULL |
-- |           7 | Grace Park  |        NULL |
-- +-------------+-------------+-------------+
-- End expected output


-- ---------------------------------------------------------------------
-- Q15. Which products have never appeared in a non-cancelled order?
--      (Products that were only in cancelled orders, or never ordered.)
-- RA: USED <- pi product_id (sigma status<>'Cancelled' (ORDER) * ORDER_ITEM)
--     NEVER <- pi product_id (PRODUCT) - USED
--     RESULT <- pi product_id, product_name, store_id (NEVER * PRODUCT)
--     The set difference is written as a correlated NOT EXISTS.
-- ---------------------------------------------------------------------
SELECT p.product_id, p.product_name, p.store_id
FROM PRODUCT p
WHERE NOT EXISTS (
    SELECT 1
    FROM ORDER_ITEM oi
    JOIN `ORDER` o ON o.order_id = oi.order_id
    WHERE oi.product_id = p.product_id
      AND o.status <> 'Cancelled'
)
ORDER BY p.product_id;

-- Expected output:
-- +------------+--------------+----------+
-- | product_id | product_name | store_id |
-- +------------+--------------+----------+
-- |          3 | USB-C Hub    |        1 |
-- |          9 | Yoga Mat     |        5 |
-- |         10 | Puzzle Cube  |        7 |
-- +------------+--------------+----------+
-- End expected output


-- ---------------------------------------------------------------------
-- Q17. Which customers have purchased from at least three different
--      stores?
--      Non-cancelled orders only. n_stores (number of distinct stores)
--      is shown in addition to the relational-algebra columns
--      customer_id and name.
-- RA: CS <- pi customer_id, store_id (sigma status<>'Cancelled' (ORDER)
--           * CHECKOUT * pi cart_id, customer_id (CART))
--     CNT(customer_id, n_stores) <- customer_id F COUNT store_id (CS)
--     RESULT <- pi customer_id, name (sigma n_stores>=3 (CNT) * CUSTS)
--     The projection in CS removes duplicate pairs, so the SQL counts
--     DISTINCT store_id; the selection on n_stores becomes HAVING.
-- ---------------------------------------------------------------------
SELECT u.user_id AS customer_id, u.name, COUNT(DISTINCT o.store_id) AS n_stores
FROM `ORDER` o
JOIN CHECKOUT ch ON ch.checkout_id = o.checkout_id
JOIN CART ca     ON ca.cart_id = ch.cart_id
JOIN `USER` u    ON u.user_id = ca.customer_id
WHERE o.status <> 'Cancelled'
GROUP BY u.user_id, u.name
HAVING COUNT(DISTINCT o.store_id) >= 3
ORDER BY n_stores DESC, u.user_id;

-- Expected output:
-- +-------------+------------+----------+
-- | customer_id | name       | n_stores |
-- +-------------+------------+----------+
-- |           1 | Alice Chen |        3 |
-- +-------------+------------+----------+
-- End expected output


-- ---------------------------------------------------------------------
-- Q18. Which product has the highest total quantity sold in each store?
--      Non-cancelled orders only. All tied products are returned. A
--      store with no non-cancelled sales has no row.
-- RA: ITEMS <- pi order_id, store_id (sigma status<>'Cancelled' (ORDER))
--              * ORDER_ITEM
--     SP(store_id, product_id, total_sold) <- store_id, product_id
--                                             F SUM quantity (ITEMS)
--     MAXS(store_id, max_sold) <- store_id F MAX total_sold (SP)
--     RESULT <- pi store_id, product_id, product_name, total_sold
--               (sigma total_sold=max_sold (SP * MAXS) * PRODUCT)
--     SP and MAXS are CTEs; the outer query regroups the sales per
--     (store, product) and HAVING keeps the groups equal to the store
--     maximum.
-- ---------------------------------------------------------------------
WITH sp AS (
    SELECT o.store_id, oi.product_id, SUM(oi.quantity) AS total_sold
    FROM `ORDER` o
    JOIN ORDER_ITEM oi ON oi.order_id = o.order_id
    WHERE o.status <> 'Cancelled'
    GROUP BY o.store_id, oi.product_id
),
maxs AS (
    SELECT store_id, MAX(total_sold) AS max_sold
    FROM sp
    GROUP BY store_id
)
SELECT o.store_id, oi.product_id, p.product_name, SUM(oi.quantity) AS total_sold
FROM `ORDER` o
JOIN ORDER_ITEM oi ON oi.order_id = o.order_id
JOIN PRODUCT p     ON p.product_id = oi.product_id
JOIN maxs m        ON m.store_id = o.store_id
WHERE o.status <> 'Cancelled'
GROUP BY o.store_id, oi.product_id, p.product_name, m.max_sold
HAVING SUM(oi.quantity) = m.max_sold
ORDER BY o.store_id, oi.product_id;

-- Expected output:
-- +----------+------------+---------------------+------------+
-- | store_id | product_id | product_name        | total_sold |
-- +----------+------------+---------------------+------------+
-- |        1 |          1 | Wireless Mouse      |          3 |
-- |        2 |          4 | Bluetooth Speaker   |          1 |
-- |        3 |          5 | SQL Fundamentals    |          3 |
-- |        3 |          6 | Data Modeling Guide |          3 |
-- |        4 |          7 | Ceramic Mug Set     |          2 |
-- +----------+------------+---------------------+------------+
-- End expected output
