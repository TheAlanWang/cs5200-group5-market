-- =====================================================================
-- CS 5200 Phase 4 - Group 5 - Online Shopping System
-- dbDDL.sql : creates every project object (11 tables with keys,
--             constraints and indexes, 1 view, 17 triggers, 4 procedures)
--
-- Target  : MySQL 8.0, InnoDB, default SQL mode (ONLY_FULL_GROUP_BY,
--           STRICT_TRANS_TABLES, ...). Tested on MySQL 8.0.46.
-- Usage   : run inside the project schema, after dbDROP.sql:
--             mysql -u group5 -p shopping < dbDROP.sql
--             mysql -u group5 -p shopping < dbDDL.sql
--           The script does not create or select a database, so the
--           same file can be tested in an isolated schema.
-- Note    : with binary logging enabled, an account without SUPER can
--           create triggers only when the server variable
--           log_bin_trust_function_creators = 1 (set once by the DBA).
--
-- Inventory : stock is changed only by triggers on immutable order
--           items. trg_order_item_ai deducts each item's quantity when the
--           item is created; trg_order_au gives the same quantities back
--           once, on Placed -> Cancelled. Every write path (procedures or
--           a DBA statement) therefore keeps stock consistent with the
--           order history. Order items are created by the checkout
--           procedure; the application account is meant to receive only
--           EXECUTE on the procedures plus narrow table privileges, so it
--           cannot insert order rows directly (a separate DBA script, not
--           part of this file, grants those privileges).
--
-- Schema  : the 11 relations of Phase 2 with their original attributes:
--   USER(user_id, name, email, password, role)
--   CUSTOMER(user_id, current_cart_id)
--   SELLER(user_id)          ADMINISTRATOR(user_id)
--   STORE(store_id, seller_id, store_name, description, status)
--   PRODUCT(product_id, store_id, product_name, price, stock_quantity, status)
--   CART(cart_id, customer_id, created_at)
--   CART_ITEM(cart_id, product_id, quantity)
--   CHECKOUT(checkout_id, cart_id)
--   ORDER(order_id, checkout_id, store_id, order_date, status, shipping_address)
--   ORDER_ITEM(order_id, product_id, quantity, unit_price)
--
-- USER and ORDER are always written as `USER` and `ORDER` because ORDER
-- is a reserved word and USER is also a built-in function name.
-- All tables are in BCNF: in every relation each nontrivial FD listed in
-- Phase 2 has a candidate key (user_id/email, order_id/(checkout_id,
-- store_id), or the composite item keys) on its left-hand side.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------

-- Status and role columns use a binary collation so that CHECK
-- constraints and comparisons are case-sensitive ('placed' is rejected).

CREATE TABLE `USER` (
    user_id   INT          NOT NULL AUTO_INCREMENT,
    name      VARCHAR(100) NOT NULL,
    email     VARCHAR(255) NOT NULL,
    password  VARCHAR(255) NOT NULL COMMENT 'password hash produced by the application',
    role      VARCHAR(10)  CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    PRIMARY KEY (user_id),
    CONSTRAINT uq_user_email UNIQUE (email),
    INDEX idx_user_role (role),
    CONSTRAINT ck_user_role  CHECK (role IN ('customer', 'seller', 'admin')),
    CONSTRAINT ck_user_email CHECK (email LIKE '_%@_%._%'),
    CONSTRAINT ck_user_name  CHECK (CHAR_LENGTH(TRIM(name)) > 0)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- The foreign key from CUSTOMER to CART is added after CART exists
-- (circular reference CUSTOMER.current_cart_id <-> CART.customer_id).
CREATE TABLE CUSTOMER (
    user_id         INT NOT NULL,
    current_cart_id INT NULL,
    PRIMARY KEY (user_id),
    CONSTRAINT uq_customer_current_cart UNIQUE (current_cart_id),
    INDEX idx_customer_cart_owner (current_cart_id, user_id),
    CONSTRAINT fk_customer_user FOREIGN KEY (user_id)
        REFERENCES `USER` (user_id) ON UPDATE RESTRICT ON DELETE RESTRICT
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE SELLER (
    user_id INT NOT NULL,
    PRIMARY KEY (user_id),
    CONSTRAINT fk_seller_user FOREIGN KEY (user_id)
        REFERENCES `USER` (user_id) ON UPDATE RESTRICT ON DELETE RESTRICT
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE ADMINISTRATOR (
    user_id INT NOT NULL,
    PRIMARY KEY (user_id),
    CONSTRAINT fk_administrator_user FOREIGN KEY (user_id)
        REFERENCES `USER` (user_id) ON UPDATE RESTRICT ON DELETE RESTRICT
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE STORE (
    store_id    INT          NOT NULL AUTO_INCREMENT,
    seller_id   INT          NOT NULL,
    store_name  VARCHAR(100) NOT NULL,
    description VARCHAR(500) NULL,
    status      VARCHAR(10)  CHARACTER SET ascii COLLATE ascii_bin NOT NULL DEFAULT 'active',
    PRIMARY KEY (store_id),
    INDEX idx_store_seller (seller_id),
    CONSTRAINT ck_store_status CHECK (status IN ('active', 'inactive')),
    CONSTRAINT ck_store_name   CHECK (CHAR_LENGTH(TRIM(store_name)) > 0),
    CONSTRAINT fk_store_seller FOREIGN KEY (seller_id)
        REFERENCES SELLER (user_id) ON UPDATE RESTRICT ON DELETE RESTRICT
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- idx_product_store_status serves the store_id foreign key and the
-- "active products of a store" lookups used by Q1 and checkout.
CREATE TABLE PRODUCT (
    product_id     INT           NOT NULL AUTO_INCREMENT,
    store_id       INT           NOT NULL,
    product_name   VARCHAR(150)  NOT NULL,
    price          DECIMAL(10,2) NOT NULL COMMENT 'current price in USD',
    stock_quantity INT           NOT NULL DEFAULT 0,
    status         VARCHAR(10)   CHARACTER SET ascii COLLATE ascii_bin NOT NULL DEFAULT 'active',
    PRIMARY KEY (product_id),
    INDEX idx_product_store_status (store_id, status),
    CONSTRAINT ck_product_price  CHECK (price >= 0),
    CONSTRAINT ck_product_stock  CHECK (stock_quantity >= 0),
    CONSTRAINT ck_product_status CHECK (status IN ('active', 'inactive')),
    CONSTRAINT ck_product_name   CHECK (CHAR_LENGTH(TRIM(product_name)) > 0),
    CONSTRAINT fk_product_store FOREIGN KEY (store_id)
        REFERENCES STORE (store_id) ON UPDATE RESTRICT ON DELETE RESTRICT
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- uq_cart_owner (cart_id, customer_id) is a superkey; it exists only as
-- the target of the composite foreign key from CUSTOMER.
CREATE TABLE CART (
    cart_id     INT      NOT NULL AUTO_INCREMENT,
    customer_id INT      NOT NULL,
    created_at  DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (cart_id),
    CONSTRAINT uq_cart_owner UNIQUE (cart_id, customer_id),
    INDEX idx_cart_customer (customer_id),
    CONSTRAINT fk_cart_customer FOREIGN KEY (customer_id)
        REFERENCES CUSTOMER (user_id) ON UPDATE RESTRICT ON DELETE RESTRICT
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- Close the CUSTOMER <-> CART cycle. Phase 2 lists the FK
-- current_cart_id -> CART(cart_id); the composite form below implies it
-- and also guarantees that the current cart is owned by that customer.
-- With MATCH SIMPLE semantics a NULL current_cart_id is not checked.
ALTER TABLE CUSTOMER
    ADD CONSTRAINT fk_customer_current_cart FOREIGN KEY (current_cart_id, user_id)
        REFERENCES CART (cart_id, customer_id) ON UPDATE RESTRICT ON DELETE RESTRICT;

CREATE TABLE CART_ITEM (
    cart_id    INT NOT NULL,
    product_id INT NOT NULL,
    quantity   INT NOT NULL,
    PRIMARY KEY (cart_id, product_id),
    INDEX idx_cart_item_product (product_id),
    CONSTRAINT ck_cart_item_quantity CHECK (quantity > 0),
    CONSTRAINT fk_cart_item_cart FOREIGN KEY (cart_id)
        REFERENCES CART (cart_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
    CONSTRAINT fk_cart_item_product FOREIGN KEY (product_id)
        REFERENCES PRODUCT (product_id) ON UPDATE RESTRICT ON DELETE RESTRICT
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE CHECKOUT (
    checkout_id INT NOT NULL AUTO_INCREMENT,
    cart_id     INT NOT NULL,
    PRIMARY KEY (checkout_id),
    INDEX idx_checkout_cart (cart_id),
    CONSTRAINT fk_checkout_cart FOREIGN KEY (cart_id)
        REFERENCES CART (cart_id) ON UPDATE RESTRICT ON DELETE RESTRICT
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- uq_order_checkout_store is the Phase 2 candidate key (checkout_id,
-- store_id): at most one order per store within a checkout. It also
-- serves the checkout_id foreign key. idx_order_store_date serves the
-- store_id foreign key and per-store date filters; idx_order_date serves
-- the date-range filter of Q13.
CREATE TABLE `ORDER` (
    order_id         INT          NOT NULL AUTO_INCREMENT,
    checkout_id      INT          NOT NULL,
    store_id         INT          NOT NULL,
    order_date       DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status           VARCHAR(10)  CHARACTER SET ascii COLLATE ascii_bin NOT NULL DEFAULT 'Placed',
    shipping_address VARCHAR(255) NOT NULL COMMENT 'address snapshot taken at checkout',
    PRIMARY KEY (order_id),
    CONSTRAINT uq_order_checkout_store UNIQUE (checkout_id, store_id),
    INDEX idx_order_store_date (store_id, order_date),
    INDEX idx_order_date (order_date),
    CONSTRAINT ck_order_status  CHECK (status IN ('Placed', 'Shipped', 'Delivered', 'Cancelled')),
    CONSTRAINT ck_order_address CHECK (CHAR_LENGTH(TRIM(shipping_address)) > 0),
    CONSTRAINT fk_order_checkout FOREIGN KEY (checkout_id)
        REFERENCES CHECKOUT (checkout_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
    CONSTRAINT fk_order_store FOREIGN KEY (store_id)
        REFERENCES STORE (store_id) ON UPDATE RESTRICT ON DELETE RESTRICT
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

-- ORDER_ITEM is the weak entity of Phase 2 (owner ORDER, partial key
-- product_id). ON DELETE RESTRICT on product_id keeps ordered products
-- from being deleted; such products are deactivated instead.
CREATE TABLE ORDER_ITEM (
    order_id   INT           NOT NULL,
    product_id INT           NOT NULL,
    quantity   INT           NOT NULL,
    unit_price DECIMAL(10,2) NOT NULL COMMENT 'purchase-time price snapshot',
    PRIMARY KEY (order_id, product_id),
    INDEX idx_order_item_product (product_id),
    CONSTRAINT ck_order_item_quantity CHECK (quantity > 0),
    CONSTRAINT ck_order_item_price    CHECK (unit_price >= 0),
    CONSTRAINT fk_order_item_order FOREIGN KEY (order_id)
        REFERENCES `ORDER` (order_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
    CONSTRAINT fk_order_item_product FOREIGN KEY (product_id)
        REFERENCES PRODUCT (product_id) ON UPDATE RESTRICT ON DELETE RESTRICT
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;


-- ---------------------------------------------------------------------
-- 2. View: one row per order with totals computed from the
--    purchase-time unit prices stored in ORDER_ITEM.
-- ---------------------------------------------------------------------

CREATE VIEW v_order_summary AS
SELECT o.order_id,
       o.checkout_id,
       ca.customer_id,
       u.name                                          AS customer_name,
       o.store_id,
       s.store_name,
       o.order_date,
       o.status,
       COUNT(oi.product_id)                            AS line_count,
       COALESCE(SUM(oi.quantity), 0)                   AS total_quantity,
       COALESCE(SUM(oi.quantity * oi.unit_price), 0.00) AS order_total
FROM `ORDER` o
JOIN CHECKOUT ch ON ch.checkout_id = o.checkout_id
JOIN CART ca     ON ca.cart_id = ch.cart_id
JOIN `USER` u    ON u.user_id = ca.customer_id
JOIN STORE s     ON s.store_id = o.store_id
LEFT JOIN ORDER_ITEM oi ON oi.order_id = o.order_id
GROUP BY o.order_id, o.checkout_id, ca.customer_id, u.name,
         o.store_id, s.store_name, o.order_date, o.status;


-- ---------------------------------------------------------------------
-- 3. Triggers
-- ---------------------------------------------------------------------

DELIMITER $$

-- 3.1 Disjoint specialization: a subtype row must match USER.role, and
--     role cannot change afterwards. (Totality - every USER has a
--     subtype row - is guaranteed by sp_register_user, see section 4.)

CREATE TRIGGER trg_user_bu BEFORE UPDATE ON `USER`
FOR EACH ROW
BEGIN
    IF NEW.role <> OLD.role THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'USER.role is immutable (disjoint specialization)';
    END IF;
END$$

CREATE TRIGGER trg_customer_bi BEFORE INSERT ON CUSTOMER
FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM `USER` WHERE user_id = NEW.user_id AND role <> 'customer') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'CUSTOMER requires a USER whose role is customer';
    END IF;
END$$

CREATE TRIGGER trg_customer_bu BEFORE UPDATE ON CUSTOMER
FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM `USER` WHERE user_id = NEW.user_id AND role <> 'customer') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'CUSTOMER requires a USER whose role is customer';
    END IF;
END$$

CREATE TRIGGER trg_seller_bi BEFORE INSERT ON SELLER
FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM `USER` WHERE user_id = NEW.user_id AND role <> 'seller') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'SELLER requires a USER whose role is seller';
    END IF;
END$$

CREATE TRIGGER trg_seller_bu BEFORE UPDATE ON SELLER
FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM `USER` WHERE user_id = NEW.user_id AND role <> 'seller') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'SELLER requires a USER whose role is seller';
    END IF;
END$$

CREATE TRIGGER trg_administrator_bi BEFORE INSERT ON ADMINISTRATOR
FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM `USER` WHERE user_id = NEW.user_id AND role <> 'admin') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'ADMINISTRATOR requires a USER whose role is admin';
    END IF;
END$$

CREATE TRIGGER trg_administrator_bu BEFORE UPDATE ON ADMINISTRATOR
FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM `USER` WHERE user_id = NEW.user_id AND role <> 'admin') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'ADMINISTRATOR requires a USER whose role is admin';
    END IF;
END$$

-- 3.2 Ownership links never change: product -> store,
--     cart -> customer, checkout -> cart.

CREATE TRIGGER trg_product_bu BEFORE UPDATE ON PRODUCT
FOR EACH ROW
BEGIN
    IF NEW.store_id <> OLD.store_id THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'PRODUCT.store_id is immutable';
    END IF;
END$$

CREATE TRIGGER trg_cart_bu BEFORE UPDATE ON CART
FOR EACH ROW
BEGIN
    IF NEW.customer_id <> OLD.customer_id THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'CART.customer_id is immutable';
    END IF;
END$$

CREATE TRIGGER trg_checkout_bu BEFORE UPDATE ON CHECKOUT
FOR EACH ROW
BEGIN
    IF NEW.cart_id <> OLD.cart_id THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'CHECKOUT.cart_id is immutable';
    END IF;
END$$

-- 3.3 Order lifecycle: orders start as Placed; legal transitions are
--     Placed -> Shipped -> Delivered and Placed -> Cancelled. Identity,
--     order date and the shipping-address snapshot are immutable.

CREATE TRIGGER trg_order_bi BEFORE INSERT ON `ORDER`
FOR EACH ROW
BEGIN
    IF NEW.status <> 'Placed' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A new order must start in status Placed';
    END IF;
END$$

CREATE TRIGGER trg_order_bu BEFORE UPDATE ON `ORDER`
FOR EACH ROW
BEGIN
    DECLARE v_msg VARCHAR(128);

    IF NEW.order_id <> OLD.order_id
       OR NEW.checkout_id <> OLD.checkout_id
       OR NEW.store_id <> OLD.store_id
       OR NEW.order_date <> OLD.order_date
       OR NEW.shipping_address COLLATE utf8mb4_bin <> OLD.shipping_address COLLATE utf8mb4_bin THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Order id, checkout, store, date and shipping address are immutable';
    END IF;

    IF NEW.status <> OLD.status
       AND NOT ((OLD.status = 'Placed'  AND NEW.status IN ('Shipped', 'Cancelled'))
             OR (OLD.status = 'Shipped' AND NEW.status = 'Delivered')) THEN
        SET v_msg = CONCAT('Illegal order status transition: ', OLD.status, ' -> ', NEW.status);
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
END$$

-- Stock restoration has a single owner: this trigger. It runs only on
-- the Placed -> Cancelled transition, and Cancelled is terminal, so the
-- items of an order are restored exactly once whichever path cancels it
-- (sp_cancel_order or an administrator UPDATE). It gives back exactly
-- the quantities that trg_order_item_ai deducted, because order items
-- can be neither updated nor deleted. It runs inside the statement that
-- changes the status, so the status change and every stock update
-- succeed or fail together.
CREATE TRIGGER trg_order_au AFTER UPDATE ON `ORDER`
FOR EACH ROW
BEGIN
    IF OLD.status = 'Placed' AND NEW.status = 'Cancelled' THEN
        UPDATE PRODUCT p
        JOIN ORDER_ITEM oi ON oi.product_id = p.product_id
        SET p.stock_quantity = p.stock_quantity + oi.quantity
        WHERE oi.order_id = NEW.order_id;
    END IF;
END$$

-- 3.4 Order items: the product must belong to the order's store, items
--     may be added only while the order is Placed, every new item
--     deducts its quantity from stock, and existing items are immutable
--     purchase-time snapshots.

CREATE TRIGGER trg_order_item_bi BEFORE INSERT ON ORDER_ITEM
FOR EACH ROW
BEGIN
    DECLARE v_order_store   INT;
    DECLARE v_order_status  VARCHAR(10);
    DECLARE v_product_store INT;

    -- Aggregates always return one row, so a missing order or product
    -- leaves NULLs here and the foreign key reports the error instead.
    SELECT MAX(store_id), MAX(status) INTO v_order_store, v_order_status
    FROM `ORDER` WHERE order_id = NEW.order_id
    FOR SHARE;

    SELECT MAX(store_id) INTO v_product_store
    FROM PRODUCT WHERE product_id = NEW.product_id;

    IF v_order_store IS NOT NULL AND v_product_store IS NOT NULL THEN
        IF v_product_store <> v_order_store THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Ordered product must belong to the order''s store';
        END IF;
        IF v_order_status <> 'Placed' THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Items can be added only while the order is Placed';
        END IF;
    END IF;
END$$

-- Stock deduction has a single owner: this trigger. It runs in the same
-- statement (and transaction) as the item insert, so an item can never
-- exist without its deduction, and the conditional UPDATE never lets
-- stock go below zero.
CREATE TRIGGER trg_order_item_ai AFTER INSERT ON ORDER_ITEM
FOR EACH ROW
BEGIN
    UPDATE PRODUCT
    SET stock_quantity = stock_quantity - NEW.quantity
    WHERE product_id = NEW.product_id
      AND stock_quantity >= NEW.quantity;

    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Insufficient stock for the ordered quantity';
    END IF;
END$$

CREATE TRIGGER trg_order_item_bu BEFORE UPDATE ON ORDER_ITEM
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'ORDER_ITEM rows are immutable purchase-time records';
END$$

CREATE TRIGGER trg_order_item_bd BEFORE DELETE ON ORDER_ITEM
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'ORDER_ITEM rows are historical records and cannot be deleted';
END$$


-- ---------------------------------------------------------------------
-- 4. Stored procedures
--    Each procedure manages its own transaction, so it must not be
--    called while the session already has a transaction open (START
--    TRANSACTION would implicitly commit it).
--    SQL SECURITY DEFINER: a procedure runs with the privileges of the
--    account that created it (the schema owner), so an application
--    account that holds only EXECUTE can place and cancel orders without
--    holding INSERT on CHECKOUT, ORDER or ORDER_ITEM.
-- ---------------------------------------------------------------------

-- 4.1 Create a user and its subtype row in one transaction (total,
--     disjoint specialization).
CREATE PROCEDURE sp_register_user(
    IN  p_name     VARCHAR(100),
    IN  p_email    VARCHAR(255),
    IN  p_password VARCHAR(255),
    IN  p_role     VARCHAR(10),
    OUT p_user_id  INT)
SQL SECURITY DEFINER
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- ck_user_role rejects any role other than the three subtypes.
    INSERT INTO `USER` (name, email, password, role)
    VALUES (p_name, p_email, p_password, p_role);
    SET p_user_id = LAST_INSERT_ID();

    IF p_role = 'customer' THEN
        INSERT INTO CUSTOMER (user_id, current_cart_id) VALUES (p_user_id, NULL);
    ELSEIF p_role = 'seller' THEN
        INSERT INTO SELLER (user_id) VALUES (p_user_id);
    ELSE
        INSERT INTO ADMINISTRATOR (user_id) VALUES (p_user_id);
    END IF;

    COMMIT;
END$$

-- 4.2 Place ONE store order from the customer's current cart.
--     One transaction: lock and validate inventory, create the checkout
--     (only for the first successful store), create the order with the
--     shipping-address snapshot, copy current prices into ORDER_ITEM
--     (trg_order_item_ai reduces stock for each inserted item), and
--     remove the ordered lines from the cart. Any error rolls back the
--     whole store order.
--     p_checkout_id: NULL creates a new checkout; otherwise the existing
--     checkout of the same current cart is reused.
CREATE PROCEDURE sp_place_store_order(
    IN    p_customer_id      INT,
    IN    p_store_id         INT,
    IN    p_shipping_address VARCHAR(255),
    INOUT p_checkout_id      INT,
    OUT   p_order_id         INT)
SQL SECURITY DEFINER
BEGIN
    DECLARE v_checkout_in  INT DEFAULT p_checkout_id;
    DECLARE v_found        INT DEFAULT 0;
    DECLARE v_cart_id      INT DEFAULT NULL;
    DECLARE v_store_status VARCHAR(10) DEFAULT NULL;
    DECLARE v_lines        INT DEFAULT 0;
    DECLARE v_inactive     INT DEFAULT 0;
    DECLARE v_short        INT DEFAULT 0;
    DECLARE v_inserted     INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_checkout_id = v_checkout_in;
        SET p_order_id = NULL;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- Lock the customer row: serializes checkouts of the same cart.
    SELECT COUNT(*), MAX(current_cart_id) INTO v_found, v_cart_id
    FROM CUSTOMER WHERE user_id = p_customer_id
    FOR UPDATE;

    IF v_found = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Checkout rejected: customer does not exist';
    END IF;
    IF v_cart_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Checkout rejected: customer has no current cart';
    END IF;
    IF p_checkout_id IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM CHECKOUT
                       WHERE checkout_id = p_checkout_id AND cart_id = v_cart_id) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Checkout rejected: checkout does not belong to the customer''s current cart';
    END IF;

    -- Shared lock: the store cannot be deactivated during this checkout.
    SELECT MAX(status) INTO v_store_status
    FROM STORE WHERE store_id = p_store_id
    FOR SHARE;

    IF v_store_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Checkout rejected: store does not exist';
    END IF;
    IF v_store_status <> 'active' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Checkout rejected: store is not active';
    END IF;

    -- Exclusive locks on this store's cart lines and their products.
    -- A competing checkout waits here and then reads the committed stock.
    SELECT COUNT(*),
           COALESCE(SUM(p.status <> 'active'), 0),
           COALESCE(SUM(p.stock_quantity < ci.quantity), 0)
      INTO v_lines, v_inactive, v_short
    FROM CART_ITEM ci
    JOIN PRODUCT p ON p.product_id = ci.product_id
    WHERE ci.cart_id = v_cart_id AND p.store_id = p_store_id
    FOR UPDATE;

    IF v_lines = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Checkout rejected: cart has no items from this store';
    END IF;
    IF v_inactive > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Checkout rejected: cart contains an inactive product';
    END IF;
    IF v_short > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Checkout rejected: insufficient stock';
    END IF;

    IF p_checkout_id IS NULL THEN
        INSERT INTO CHECKOUT (cart_id) VALUES (v_cart_id);
        SET p_checkout_id = LAST_INSERT_ID();
    END IF;

    -- uq_order_checkout_store rejects a second order for this store.
    INSERT INTO `ORDER` (checkout_id, store_id, order_date, status, shipping_address)
    VALUES (p_checkout_id, p_store_id, NOW(), 'Placed', p_shipping_address);
    SET p_order_id = LAST_INSERT_ID();

    -- Copy the locked lines with their current prices. Each INSERT fires
    -- trg_order_item_ai, which deducts the stock. The rows are inserted
    -- one by one from a cursor because MySQL does not let a trigger
    -- update PRODUCT while the triggering statement itself reads PRODUCT
    -- (INSERT ... SELECT ... FROM PRODUCT would fail with error 1442).
    BEGIN
        DECLARE v_done       BOOLEAN DEFAULT FALSE;
        DECLARE v_product_id INT;
        DECLARE v_quantity   INT;
        DECLARE v_price      DECIMAL(10,2);
        DECLARE cur_lines CURSOR FOR
            SELECT ci.product_id, ci.quantity, p.price
            FROM CART_ITEM ci
            JOIN PRODUCT p ON p.product_id = ci.product_id
            WHERE ci.cart_id = v_cart_id AND p.store_id = p_store_id
            ORDER BY ci.product_id;
        DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;

        OPEN cur_lines;
        line_loop: LOOP
            FETCH cur_lines INTO v_product_id, v_quantity, v_price;
            IF v_done THEN
                LEAVE line_loop;
            END IF;
            INSERT INTO ORDER_ITEM (order_id, product_id, quantity, unit_price)
            VALUES (p_order_id, v_product_id, v_quantity, v_price);
            SET v_inserted = v_inserted + 1;
        END LOOP;
        CLOSE cur_lines;
    END;

    IF v_inserted <> v_lines THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Checkout rejected: cart changed during checkout';
    END IF;

    DELETE ci
    FROM CART_ITEM ci
    JOIN PRODUCT p ON p.product_id = ci.product_id
    WHERE ci.cart_id = v_cart_id AND p.store_id = p_store_id;

    COMMIT;
END$$

-- 4.3 Check out the whole current cart: one independent store order per
--     store (ascending store_id). A failed store order is rolled back on
--     its own and its lines stay in the cart; the other stores continue.
--     p_checkout_id is NULL when no store order succeeded, so a persisted
--     checkout always has at least one order.
CREATE PROCEDURE sp_checkout_cart(
    IN  p_customer_id      INT,
    IN  p_shipping_address VARCHAR(255),
    OUT p_checkout_id      INT,
    OUT p_orders_placed    INT,
    OUT p_failed_stores    VARCHAR(1000))
SQL SECURITY DEFINER
BEGIN
    DECLARE v_cart_id    INT DEFAULT NULL;
    DECLARE v_store_id   INT DEFAULT NULL;
    DECLARE v_last_store INT DEFAULT 0;
    DECLARE v_order_id   INT DEFAULT NULL;
    DECLARE v_failed     BOOLEAN DEFAULT FALSE;
    DECLARE v_msg        VARCHAR(255) DEFAULT NULL;

    SET p_checkout_id = NULL;
    SET p_orders_placed = 0;
    SET p_failed_stores = '';

    SET v_cart_id = (SELECT current_cart_id FROM CUSTOMER WHERE user_id = p_customer_id);
    IF v_cart_id IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Checkout rejected: customer has no current cart';
    END IF;

    store_loop: LOOP
        SET v_store_id = (SELECT MIN(p.store_id)
                          FROM CART_ITEM ci
                          JOIN PRODUCT p ON p.product_id = ci.product_id
                          WHERE ci.cart_id = v_cart_id AND p.store_id > v_last_store);
        IF v_store_id IS NULL THEN
            LEAVE store_loop;
        END IF;

        SET v_failed = FALSE;
        BEGIN
            DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
            BEGIN
                GET DIAGNOSTICS CONDITION 1 v_msg = MESSAGE_TEXT;
                SET v_failed = TRUE;
            END;
            CALL sp_place_store_order(p_customer_id, v_store_id, p_shipping_address,
                                      p_checkout_id, v_order_id);
        END;

        IF v_failed THEN
            SET p_failed_stores = LEFT(CONCAT(p_failed_stores,
                                              IF(p_failed_stores = '', '', '; '),
                                              'store ', v_store_id, ': ', v_msg), 1000);
        ELSE
            SET p_orders_placed = p_orders_placed + 1;
        END IF;
        SET v_last_store = v_store_id;
    END LOOP;

    IF p_orders_placed = 0 THEN
        SET p_checkout_id = NULL;
    END IF;
END$$

-- 4.4 Cancel an order on behalf of its owner. The order row is locked,
--     ownership (ORDER -> CHECKOUT -> CART -> customer) and eligibility
--     (status Placed) are checked, and the status change fires
--     trg_order_au, which restores stock in the same transaction. A
--     second call sees Cancelled and is rejected, so stock is restored
--     only once.
CREATE PROCEDURE sp_cancel_order(
    IN p_order_id    INT,
    IN p_customer_id INT)
SQL SECURITY DEFINER
BEGIN
    DECLARE v_status VARCHAR(10) DEFAULT NULL;
    DECLARE v_owner  INT DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT MAX(o.status), MAX(ca.customer_id) INTO v_status, v_owner
    FROM `ORDER` o
    JOIN CHECKOUT ch ON ch.checkout_id = o.checkout_id
    JOIN CART ca     ON ca.cart_id = ch.cart_id
    WHERE o.order_id = p_order_id
    FOR UPDATE OF o;

    IF v_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cancellation rejected: order does not exist';
    END IF;
    IF NOT (v_owner <=> p_customer_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cancellation rejected: order does not belong to this customer';
    END IF;
    IF v_status = 'Cancelled' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cancellation rejected: order is already cancelled';
    END IF;
    IF v_status <> 'Placed' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cancellation rejected: only Placed orders can be cancelled';
    END IF;

    UPDATE `ORDER`
    SET status = 'Cancelled'
    WHERE order_id = p_order_id AND status = 'Placed';

    COMMIT;
END$$

DELIMITER ;
