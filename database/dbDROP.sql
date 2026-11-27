-- =====================================================================
-- CS 5200 Phase 4 - Group 5 - Online Shopping System
-- dbDROP.sql : removes every object created by dbDDL.sql / dbDML.sql
--
-- Usage : mysql -u group5 -p shopping < dbDROP.sql
-- Safe to run repeatedly (every statement checks for existence).
-- Only the objects listed below are dropped; the database itself and
-- any other tables in it (for example Django's auth_* and django_*
-- tables) are left untouched.
-- Indexes, keys and CHECK constraints belong to their tables and are
-- removed together with them. Server-level accounts and roles (for
-- example the application role created by the DBA) are not schema
-- objects of this script and are managed by the DBA.
-- =====================================================================

-- 1. View
DROP VIEW IF EXISTS v_order_summary;

-- 2. Stored procedures (sp_checkout_cart calls sp_place_store_order)
DROP PROCEDURE IF EXISTS sp_checkout_cart;
DROP PROCEDURE IF EXISTS sp_place_store_order;
DROP PROCEDURE IF EXISTS sp_cancel_order;
DROP PROCEDURE IF EXISTS sp_register_user;

-- 3. Triggers (dropped explicitly before their tables)
DROP TRIGGER IF EXISTS trg_order_item_bd;
DROP TRIGGER IF EXISTS trg_order_item_bu;
DROP TRIGGER IF EXISTS trg_order_item_ai;
DROP TRIGGER IF EXISTS trg_order_item_bi;
DROP TRIGGER IF EXISTS trg_order_au;
DROP TRIGGER IF EXISTS trg_order_bu;
DROP TRIGGER IF EXISTS trg_order_bi;
DROP TRIGGER IF EXISTS trg_checkout_bu;
DROP TRIGGER IF EXISTS trg_cart_bu;
DROP TRIGGER IF EXISTS trg_product_bu;
DROP TRIGGER IF EXISTS trg_administrator_bu;
DROP TRIGGER IF EXISTS trg_administrator_bi;
DROP TRIGGER IF EXISTS trg_seller_bu;
DROP TRIGGER IF EXISTS trg_seller_bi;
DROP TRIGGER IF EXISTS trg_customer_bu;
DROP TRIGGER IF EXISTS trg_customer_bi;
DROP TRIGGER IF EXISTS trg_user_bu;

-- 4. Break the CUSTOMER -> CART foreign key of the circular reference,
--    if it exists. MySQL 8.0 has no DROP FOREIGN KEY IF EXISTS, so the
--    statement is chosen from information_schema. Foreign-key checks
--    stay enabled throughout.
SET @g5_fk_count := (
    SELECT COUNT(*)
    FROM information_schema.TABLE_CONSTRAINTS
    WHERE CONSTRAINT_SCHEMA = DATABASE()
      AND TABLE_NAME = 'CUSTOMER'
      AND CONSTRAINT_NAME = 'fk_customer_current_cart'
      AND CONSTRAINT_TYPE = 'FOREIGN KEY');
SET @g5_sql := IF(@g5_fk_count > 0,
                  'ALTER TABLE CUSTOMER DROP FOREIGN KEY fk_customer_current_cart',
                  'DO 0');
PREPARE g5_stmt FROM @g5_sql;
EXECUTE g5_stmt;
DEALLOCATE PREPARE g5_stmt;
SET @g5_fk_count := NULL, @g5_sql := NULL;

-- 5. Tables, children before parents
DROP TABLE IF EXISTS ORDER_ITEM;
DROP TABLE IF EXISTS `ORDER`;
DROP TABLE IF EXISTS CHECKOUT;
DROP TABLE IF EXISTS CART_ITEM;
DROP TABLE IF EXISTS CART;
DROP TABLE IF EXISTS PRODUCT;
DROP TABLE IF EXISTS STORE;
DROP TABLE IF EXISTS ADMINISTRATOR;
DROP TABLE IF EXISTS SELLER;
DROP TABLE IF EXISTS CUSTOMER;
DROP TABLE IF EXISTS `USER`;
