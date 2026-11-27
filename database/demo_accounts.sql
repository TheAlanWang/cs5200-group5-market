-- =====================================================================
-- CS 5200 Phase 5 - Group 5 - Online Shopping System
-- demo_accounts.sql : three easy-to-remember accounts for the demo
--
-- Usage : run after dbDML.sql (reset_db.sh does this automatically)
--   customer@gmail.com  customer, empty cart
--   seller@gmail.com    seller, owns the store "Campus Corner"
--   admin@gmail.com     administrator
-- The password of all three accounts is demo1234 (PBKDF2-SHA256 hashes
-- made by Django's make_password). Ids come from AUTO_INCREMENT.
-- This file is separate from dbDML.sql so the expected output written in
-- dbSQL.sql still describes dbDML.sql alone.
-- =====================================================================

START TRANSACTION;

INSERT INTO `USER` (name, email, password, role)
VALUES ('Demo Customer', 'customer@gmail.com', 'pbkdf2_sha256$1000000$6tAPqZiqWuQpVXZ20u9lCF$oidPov/bTy9EUCHBGe9HhRnVfXGGvhf7lUj/3MYvEcg=', 'customer');
INSERT INTO CUSTOMER (user_id, current_cart_id) VALUES (LAST_INSERT_ID(), NULL);

INSERT INTO `USER` (name, email, password, role)
VALUES ('Demo Seller', 'seller@gmail.com', 'pbkdf2_sha256$1000000$QAW2CBF0K6nQLwDeApiwqI$yUR8+UbDkkMpF1haKDABmXY2vVfBK3L2aU9pE+rcY/c=', 'seller');
SET @demo_seller := LAST_INSERT_ID();
INSERT INTO SELLER (user_id) VALUES (@demo_seller);

INSERT INTO `USER` (name, email, password, role)
VALUES ('Demo Admin', 'admin@gmail.com', 'pbkdf2_sha256$1000000$P7kXqFdm78smX2s1FgHf63$fXqW+AxS/21DJa+NVxyGdufyOZJ0FzHFRDiaSwLPcPk=', 'admin');
INSERT INTO ADMINISTRATOR (user_id) VALUES (LAST_INSERT_ID());

INSERT INTO STORE (seller_id, store_name, description, status)
VALUES (@demo_seller, 'Campus Corner', 'Stationery and everyday items for students', 'active');
SET @demo_store := LAST_INSERT_ID();

INSERT INTO PRODUCT (store_id, product_name, price, stock_quantity, status) VALUES
    (@demo_store, 'Notebook Set',    12.00, 50, 'active'),
    (@demo_store, 'Water Bottle',    18.00, 30, 'active'),
    (@demo_store, 'Desk Organizer',  24.00,  0, 'active');

COMMIT;
