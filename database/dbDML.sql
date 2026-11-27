-- =====================================================================
-- CS 5200 Phase 4 - Group 5 - Online Shopping System
-- dbDML.sql : deterministic sample data for every table
--
-- Usage : mysql -u group5 -p shopping < dbDML.sql   (after dbDDL.sql)
-- All ids, dates, prices and quantities are fixed so that the expected
-- output in dbSQL.sql is reproducible. Foreign-key checks stay enabled;
-- the CUSTOMER <-> CART cycle is loaded in three steps (customers with
-- no current cart, then carts, then UPDATE of current_cart_id).
--
-- Row counts: USER 21, CUSTOMER 7, SELLER 7, ADMINISTRATOR 7, STORE 7,
--             PRODUCT 10, CART 8, CART_ITEM 10, CHECKOUT 7, ORDER 10,
--             ORDER_ITEM 11.
-- USER exception: USER has a total, disjoint specialization, so every
-- user is exactly one of CUSTOMER, SELLER or ADMINISTRATOR. Giving each
-- subtype 7 rows requires 7 + 7 + 7 = 21 USER rows; USER cannot be cut
-- to 10 rows without leaving a subtype below the 7-row target.
-- ORDER_ITEM has 11 rows because 10 orders each need at least one item
-- and order 7 shows an order with more than one product.
--
-- Orders are loaded the way the database allows them to exist: inserted
-- as Placed, then moved through legal transitions by UPDATE (checked by
-- trg_order_bu). Inventory follows the same rules as live checkouts:
--   * every ORDER_ITEM insert fires trg_order_item_ai, which deducts
--     its quantity from PRODUCT.stock_quantity;
--   * the two Placed -> Cancelled updates fire trg_order_au, which
--     gives those items' quantities back exactly once.
-- The stock values inserted into PRODUCT are therefore the opening
-- inventory before any of these orders; no statement in this script
-- adjusts stock by hand. Opening -> final stock:
--   P1 43 -> 40 (orders 1, 4)    P2 4 -> 3 (order 8)
--   P4 13 -> 12 (order 2; order 6 deducted then restored)
--   P5 28 -> 25 (orders 3, 10)   P6 9 -> 6 (order 9)
--   P7 17 -> 15 (order 7)        P8 9 -> 8 (order 7)
--   P9 20 -> 20 (order 5 deducted then restored)   P3, P10 unchanged
-- =====================================================================

START TRANSACTION;

-- ---------------------------------------------------------------------
-- USER: 1-7 customers, 8-14 sellers, 15-21 administrators.
-- password holds real PBKDF2-SHA256 hashes made by Django's make_password.
-- Every sample account uses the demo password demo1234; each hash has
-- its own random salt, so the 21 hash strings are all different.
-- ---------------------------------------------------------------------
INSERT INTO `USER` (user_id, name, email, password, role) VALUES
    ( 1, 'Alice Chen',   'alice.chen@example.com',   'pbkdf2_sha256$1000000$lOukivOK3GEHYNJOvWPbRD$13tH3WxID9f8yvREntFMJDTm3DAp9ruKQxGhdYT9IVI=',  'customer'),
    ( 2, 'Brian Lee',    'brian.lee@example.com',    'pbkdf2_sha256$1000000$NYvnUrQFjaOrZjHvaA3hwJ$TqeAuHZdHNcOtXSnBQ19ZUKG2vCyzl9UPH2VLHVoaoI=',  'customer'),
    ( 3, 'Carmen Diaz',  'carmen.diaz@example.com',  'pbkdf2_sha256$1000000$HCElrIqOe4kBqT7WbE81h8$2jnUBBhTiDI2/EG7uATSn05sHc/SPhSLjT1q+mxEv0U=', 'customer'),
    ( 4, 'David Kim',    'david.kim@example.com',    'pbkdf2_sha256$1000000$zgX4IejaczlMF0fyepzLjO$MassC3VqiqzwlQBorjVYhgUAIjfmCJB4m4PnVr3AvUk=',  'customer'),
    ( 5, 'Emma Wong',    'emma.wong@example.com',    'pbkdf2_sha256$1000000$yExAzlDJPPq6Z1XaAV26pO$dwRQp57iWdzAMFjZSiK+IRBEaQdQk9Ux34XFGftvVBI=',   'customer'),
    ( 6, 'Farid Khan',   'farid.khan@example.com',   'pbkdf2_sha256$1000000$vHs0ZUQADpKL3U3kZ7XDEQ$j5xyaBObbA+UvRWYY7jj9su0T5RN/u3OMBLXDDDBRtk=',  'customer'),
    ( 7, 'Grace Park',   'grace.park@example.com',   'pbkdf2_sha256$1000000$xzlhGUUoRLCs9vRm9UpYJI$m5RdAoIejSohbdrFYPRobNaht/dRQNDsEFaBGU7YzSA=',  'customer'),
    ( 8, 'Henry Adams',  'henry.adams@example.com',  'pbkdf2_sha256$1000000$cpcQMvz1O6NyLy1rzly0Yq$ltbFaQt1Yu42F8AA8EKDcRs1w3t+bgqM4LTNsVJF4io=',  'seller'),
    ( 9, 'Irene Baker',  'irene.baker@example.com',  'pbkdf2_sha256$1000000$gM90q58R7na0HjXifF7DPP$tXJl3UR1H2FIJEkgRnj5UuMmJBdHjbDGOvDbqjm/Brs=',  'seller'),
    (10, 'Jack Carter',  'jack.carter@example.com',  'pbkdf2_sha256$1000000$ucLbCoyg158hvXvVM3XKJO$DOsZ9yA/TR5P0PK3TqNt3b9cXZHSNVrfEyHeMJhdT30=',   'seller'),
    (11, 'Karen Davis',  'karen.davis@example.com',  'pbkdf2_sha256$1000000$AfVoid8PPmbVOSYFpqMIsm$OOFPRjU62dILIgJmmbJKMI/aDRCuGuYqrEvbKphxMgs=',  'seller'),
    (12, 'Leo Evans',    'leo.evans@example.com',    'pbkdf2_sha256$1000000$IOTEIxrbD314ro77oxlWbp$QPIAjYOlnHlPEN0P5OeYXTJUNVyMH5ILYlWICLg9NNk=',    'seller'),
    (13, 'Mia Foster',   'mia.foster@example.com',   'pbkdf2_sha256$1000000$oJVg8IOwAOsgYcQWCmyZD0$io4ObypANc3Axzu10RuTTHDBtCDC8K29CAuIyGo8cIc=',    'seller'),
    (14, 'Noah Green',   'noah.green@example.com',   'pbkdf2_sha256$1000000$N09BonivsST5I1ttHB5cnN$wj1MRah/TaWfGYC/sfnPGSsF4sWs7TSkB5PU58DM3aA=',   'seller'),
    (15, 'Olivia Hall',  'olivia.hall@example.com',  'pbkdf2_sha256$1000000$1rutwcz0li0pANHyZIdJFF$t9wdu5ApwcfAHN/ijJdhTXlzr3Qtcg95bJLzWct8cwg=', 'admin'),
    (16, 'Paul Irwin',   'paul.irwin@example.com',   'pbkdf2_sha256$1000000$MCZcTVUrKnSSaYCPvkAl78$qsnftJq75fza48RAQqoCncy47EhpC5ZG0GtDaXhv5Kk=',   'admin'),
    (17, 'Quinn Jones',  'quinn.jones@example.com',  'pbkdf2_sha256$1000000$PCGL40Xn7SA9sbGkx48r0r$RM5nvHZcky6FC2Q6e0JNTO5X7XepBifONFC0KT2Und0=',  'admin'),
    (18, 'Rachel King',  'rachel.king@example.com',  'pbkdf2_sha256$1000000$jqnIUit8ZEbN5KHlwld0OL$G7Oi5yCRtvZ7KfNv+i6bMyjhYIYSvfkJUjbFt674vq0=', 'admin'),
    (19, 'Sam Lewis',    'sam.lewis@example.com',    'pbkdf2_sha256$1000000$rIenkTsTWXAZiTwJlnnH9w$zWLFN7/llKKxYqMfzuWyQGn+Vfhf5B7Ky+nylkV8pvk=',    'admin'),
    (20, 'Tina Moore',   'tina.moore@example.com',   'pbkdf2_sha256$1000000$pqxEtu1KhEuBkFIeEtU3eE$Oo+rY2VIru/l4gsN5fAEnCB99YGVVL06H9ooDZ1hCR4=',   'admin'),
    (21, 'Uma Nash',     'uma.nash@example.com',     'pbkdf2_sha256$1000000$3hXlaKy6pttVxGJAoZ28Qh$slM55+dTygb2iYycLU+U/sdrBhRl0qHIZ1ecmdu7l3M=',    'admin');

-- Customers start without a current cart (set after CART is loaded).
INSERT INTO CUSTOMER (user_id, current_cart_id) VALUES
    (1, NULL), (2, NULL), (3, NULL), (4, NULL), (5, NULL), (6, NULL), (7, NULL);

INSERT INTO SELLER (user_id) VALUES
    (8), (9), (10), (11), (12), (13), (14);

INSERT INTO ADMINISTRATOR (user_id) VALUES
    (15), (16), (17), (18), (19), (20), (21);

-- ---------------------------------------------------------------------
-- STORE: seller 8 owns two stores; seller 14 owns none.
-- Store 6 has no products and store 7 is inactive (no sales in either).
-- ---------------------------------------------------------------------
INSERT INTO STORE (store_id, seller_id, store_name, description, status) VALUES
    (1,  8, 'TechHub',        'Computer accessories',         'active'),
    (2,  8, 'GadgetGarage',   'Audio and portable gadgets',   'active'),
    (3,  9, 'BookNook',       'Technical books',              'active'),
    (4, 10, 'HomeEssentials', 'Kitchen and home office',      'active'),
    (5, 11, 'SportZone',      'Fitness equipment',            'active'),
    (6, 12, 'GreenGrocer',    'Organic food (opening soon)',  'active'),
    (7, 13, 'ToyTown',        'Toys and puzzles',             'inactive');

-- ---------------------------------------------------------------------
-- PRODUCT: price is the CURRENT price (several differ from the
-- historical unit prices in ORDER_ITEM); stock_quantity is the opening
-- inventory (see the header). Final state after this script:
--   product 2  low stock (3)          product 3  zero stock
--   product 8  sold once, then deactivated at the end (kept, not deleted)
--   product 10 active, in inactive store 7
-- ---------------------------------------------------------------------
INSERT INTO PRODUCT (product_id, store_id, product_name, price, stock_quantity, status) VALUES
    ( 1, 1, 'Wireless Mouse',      25.00, 43, 'active'),
    ( 2, 1, 'Mechanical Keyboard', 89.00,  4, 'active'),
    ( 3, 1, 'USB-C Hub',           45.00,  0, 'active'),
    ( 4, 2, 'Bluetooth Speaker',   55.00, 13, 'active'),
    ( 5, 3, 'SQL Fundamentals',    42.00, 28, 'active'),
    ( 6, 3, 'Data Modeling Guide', 52.00,  9, 'active'),
    ( 7, 4, 'Ceramic Mug Set',     30.00, 17, 'active'),
    ( 8, 4, 'Desk Lamp',           35.00,  9, 'active'),
    ( 9, 5, 'Yoga Mat',            28.00, 20, 'active'),
    (10, 7, 'Puzzle Cube',         15.00, 10, 'active');

-- ---------------------------------------------------------------------
-- CART: carts 1 and 4 are historical (their owners have newer carts);
-- customer 7 has never had a cart.
-- ---------------------------------------------------------------------
INSERT INTO CART (cart_id, customer_id, created_at) VALUES
    (1, 1, '2026-09-01 09:00:00'),
    (2, 2, '2026-09-15 12:00:00'),
    (3, 3, '2026-10-10 08:30:00'),
    (4, 4, '2026-10-01 19:10:00'),
    (5, 5, '2026-10-08 10:00:00'),
    (6, 1, '2026-10-10 20:00:00'),
    (7, 4, '2026-10-20 15:00:00'),
    (8, 6, '2026-10-26 09:45:00');

-- Close the cycle: each current cart is owned by that customer
-- (enforced by fk_customer_current_cart).
UPDATE CUSTOMER SET current_cart_id = 6 WHERE user_id = 1;
UPDATE CUSTOMER SET current_cart_id = 2 WHERE user_id = 2;
UPDATE CUSTOMER SET current_cart_id = 3 WHERE user_id = 3;
UPDATE CUSTOMER SET current_cart_id = 7 WHERE user_id = 4;
UPDATE CUSTOMER SET current_cart_id = 5 WHERE user_id = 5;
UPDATE CUSTOMER SET current_cart_id = 8 WHERE user_id = 6;

-- ---------------------------------------------------------------------
-- CART_ITEM: contents of the current carts (adding items does not
-- reserve stock). Cart 6 spans three stores; cart 3 holds the
-- zero-stock product 3; cart 7 holds product 10 of inactive store 7.
-- ---------------------------------------------------------------------
INSERT INTO CART_ITEM (cart_id, product_id, quantity) VALUES
    (6,  1, 1),
    (6,  5, 2),
    (6,  9, 1),
    (2,  2, 1),
    (3,  3, 1),
    (3,  4, 2),
    (5,  7, 1),
    (7,  6, 1),
    (7, 10, 1),
    (8,  9, 3);

-- ---------------------------------------------------------------------
-- CHECKOUT: cart 2 was checked out twice (CART 0..N CHECKOUT).
-- ---------------------------------------------------------------------
INSERT INTO CHECKOUT (checkout_id, cart_id) VALUES
    (1, 1),
    (2, 2),
    (3, 4),
    (4, 5),
    (5, 6),
    (6, 3),
    (7, 2);

-- ---------------------------------------------------------------------
-- ORDER: one order per store within a checkout. Checkout 1 was split
-- into three store orders. Every order is inserted as Placed.
-- ---------------------------------------------------------------------
INSERT INTO `ORDER` (order_id, checkout_id, store_id, order_date, status, shipping_address) VALUES
    ( 1, 1, 1, '2026-09-05 10:15:00', 'Placed', '12 Beacon St, Boston, MA 02108'),
    ( 2, 1, 2, '2026-09-05 10:15:00', 'Placed', '12 Beacon St, Boston, MA 02108'),
    ( 3, 1, 3, '2026-09-05 10:15:00', 'Placed', '12 Beacon St, Boston, MA 02108'),
    ( 4, 2, 1, '2026-09-20 14:30:00', 'Placed', '88 Market St, San Jose, CA 95113'),
    ( 5, 2, 5, '2026-09-20 14:30:00', 'Placed', '88 Market St, San Jose, CA 95113'),
    ( 6, 3, 2, '2026-10-05 09:00:00', 'Placed', '5 Lake Ave, Seattle, WA 98101'),
    ( 7, 4, 4, '2026-10-12 16:45:00', 'Placed', '230 Pine Rd, Austin, TX 78701'),
    ( 8, 5, 1, '2026-10-16 11:20:00', 'Placed', '40 Harbor Way, Boston, MA 02110'),
    ( 9, 6, 3, '2026-10-18 13:05:00', 'Placed', '17 Oak Ln, Portland, OR 97201'),
    (10, 7, 3, '2026-10-25 18:40:00', 'Placed', '88 Market St, San Jose, CA 95113');

-- ---------------------------------------------------------------------
-- ORDER_ITEM: unit_price is the purchase-time price. Each product
-- belongs to its order's store (checked by trg_order_item_bi), and each
-- row deducts its quantity from stock (trg_order_item_ai).
-- Historical prices that differ from the current price:
--   product 1 22.00 (now 25.00), product 4 60.00 / 58.00 (now 55.00),
--   product 5 35.00 / 39.00 (now 42.00), product 7 27.50 (now 30.00).
-- ---------------------------------------------------------------------
INSERT INTO ORDER_ITEM (order_id, product_id, quantity, unit_price) VALUES
    ( 1, 1, 2, 22.00),
    ( 2, 4, 1, 60.00),
    ( 3, 5, 2, 35.00),
    ( 4, 1, 1, 22.00),
    ( 5, 9, 2, 28.00),
    ( 6, 4, 1, 58.00),
    ( 7, 7, 2, 27.50),
    ( 7, 8, 1, 35.00),
    ( 8, 2, 1, 89.00),
    ( 9, 6, 3, 52.00),
    (10, 5, 1, 39.00);

-- ---------------------------------------------------------------------
-- Order history through legal status transitions.
-- Final statuses: Delivered 1, 2, 3, 4, 7, 10; Shipped 8; Placed 9;
-- Cancelled 5, 6.
-- ---------------------------------------------------------------------
UPDATE `ORDER` SET status = 'Shipped'   WHERE order_id IN (1, 2, 3, 4, 7, 8, 10);
UPDATE `ORDER` SET status = 'Delivered' WHERE order_id IN (1, 2, 3, 4, 7, 10);
-- Fires trg_order_au: product 9 18 -> 20, product 4 11 -> 12.
UPDATE `ORDER` SET status = 'Cancelled' WHERE order_id IN (5, 6);

-- The Desk Lamp is discontinued: deactivated, not deleted, because
-- order 7 references it.
UPDATE PRODUCT SET status = 'inactive' WHERE product_id = 8;

COMMIT;
