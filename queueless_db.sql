-- ============================================================
-- QueueLess Ghana - Database Script
-- Database name (use this everywhere): queueless_db
-- Stack: MySQL / MariaDB (XAMPP), PHP
-- ============================================================

DROP DATABASE IF EXISTS queueless_db;
CREATE DATABASE queueless_db
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;
USE queueless_db;

-- ------------------------------------------------------------
-- 1. roles
-- ------------------------------------------------------------
CREATE TABLE roles (
    role_id     TINYINT UNSIGNED NOT NULL AUTO_INCREMENT,
    role_name   VARCHAR(30) NOT NULL,
    description VARCHAR(150) NULL,
    PRIMARY KEY (role_id),
    UNIQUE KEY uq_roles_name (role_name)
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- 2. users (customers, business owners/staff, admins)
-- ------------------------------------------------------------
CREATE TABLE users (
    user_id       INT UNSIGNED NOT NULL AUTO_INCREMENT,
    role_id       TINYINT UNSIGNED NOT NULL,
    full_name     VARCHAR(100) NOT NULL,
    email         VARCHAR(120) NOT NULL,
    phone         VARCHAR(20)  NULL,
    index_number  VARCHAR(30)  NULL,           -- student index number (customers)
    password_hash VARCHAR(255) NOT NULL,       -- use password_hash() in PHP
    is_active     TINYINT(1) NOT NULL DEFAULT 1,
    created_at    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id),
    UNIQUE KEY uq_users_email (email),
    UNIQUE KEY uq_users_index (index_number),
    KEY idx_users_role (role_id),
    CONSTRAINT fk_users_role FOREIGN KEY (role_id)
        REFERENCES roles (role_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- 3. businesses (barbershops / salons)
-- ------------------------------------------------------------
CREATE TABLE businesses (
    business_id   INT UNSIGNED NOT NULL AUTO_INCREMENT,
    owner_id      INT UNSIGNED NOT NULL,
    business_name VARCHAR(120) NOT NULL,
    business_type ENUM('barbershop','salon','both') NOT NULL DEFAULT 'barbershop',
    description   TEXT NULL,
    location      VARCHAR(150) NOT NULL,
    city          VARCHAR(60) NULL,
    phone         VARCHAR(20) NULL,
    opening_time  TIME NOT NULL DEFAULT '08:00:00',
    closing_time  TIME NOT NULL DEFAULT '19:00:00',
    queue_status  ENUM('open','paused','closed') NOT NULL DEFAULT 'closed',
    is_active     TINYINT(1) NOT NULL DEFAULT 1,
    created_at    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (business_id),
    KEY idx_business_owner (owner_id),
    KEY idx_business_status (queue_status, is_active),
    CONSTRAINT fk_business_owner FOREIGN KEY (owner_id)
        REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- 4. business_staff (barbers / stylists / operators of a business)
-- ------------------------------------------------------------
CREATE TABLE business_staff (
    staff_id    INT UNSIGNED NOT NULL AUTO_INCREMENT,
    business_id INT UNSIGNED NOT NULL,
    user_id     INT UNSIGNED NOT NULL,
    position    VARCHAR(60) NULL,
    is_active   TINYINT(1) NOT NULL DEFAULT 1,
    created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (staff_id),
    UNIQUE KEY uq_staff_business_user (business_id, user_id),
    CONSTRAINT fk_staff_business FOREIGN KEY (business_id)
        REFERENCES businesses (business_id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_staff_user FOREIGN KEY (user_id)
        REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- 5. services (offered by each business)
-- ------------------------------------------------------------
CREATE TABLE services (
    service_id       INT UNSIGNED NOT NULL AUTO_INCREMENT,
    business_id      INT UNSIGNED NOT NULL,
    service_name     VARCHAR(100) NOT NULL,
    description      VARCHAR(255) NULL,
    price            DECIMAL(10,2) NOT NULL DEFAULT 0.00,   -- GH¢
    duration_minutes SMALLINT UNSIGNED NOT NULL DEFAULT 30, -- used for waiting-time estimate
    is_available     TINYINT(1) NOT NULL DEFAULT 1,
    created_at       TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at       TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (service_id),
    UNIQUE KEY uq_service_per_business (business_id, service_name),
    CONSTRAINT chk_service_price CHECK (price >= 0),
    CONSTRAINT fk_service_business FOREIGN KEY (business_id)
        REFERENCES businesses (business_id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- 6. queue_tickets (customer joins a queue for a service)
-- ------------------------------------------------------------
CREATE TABLE queue_tickets (
    ticket_id        INT UNSIGNED NOT NULL AUTO_INCREMENT,
    business_id      INT UNSIGNED NOT NULL,
    service_id       INT UNSIGNED NOT NULL,
    customer_id      INT UNSIGNED NOT NULL,
    queue_date       DATE NOT NULL,
    ticket_number    SMALLINT UNSIGNED NOT NULL,           -- resets daily per business
    status           ENUM('waiting','called','in_service','completed','cancelled','no_show')
                     NOT NULL DEFAULT 'waiting',
    estimated_wait_minutes SMALLINT UNSIGNED NULL,
    joined_at        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    called_at        DATETIME NULL,
    started_at       DATETIME NULL,
    completed_at     DATETIME NULL,
    handled_by       INT UNSIGNED NULL,                    -- staff user who served the ticket
    notes            VARCHAR(255) NULL,
    PRIMARY KEY (ticket_id),
    UNIQUE KEY uq_ticket_daily (business_id, queue_date, ticket_number),
    KEY idx_ticket_queue (business_id, queue_date, status),
    KEY idx_ticket_customer (customer_id, queue_date),
    CONSTRAINT fk_ticket_business FOREIGN KEY (business_id)
        REFERENCES businesses (business_id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_ticket_service FOREIGN KEY (service_id)
        REFERENCES services (service_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_ticket_customer FOREIGN KEY (customer_id)
        REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_ticket_handler FOREIGN KEY (handled_by)
        REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- 7. ticket_status_history (audit trail of workflow changes)
-- ------------------------------------------------------------
CREATE TABLE ticket_status_history (
    history_id  INT UNSIGNED NOT NULL AUTO_INCREMENT,
    ticket_id   INT UNSIGNED NOT NULL,
    old_status  VARCHAR(20) NULL,
    new_status  VARCHAR(20) NOT NULL,
    changed_by  INT UNSIGNED NULL,
    changed_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (history_id),
    KEY idx_history_ticket (ticket_id),
    CONSTRAINT fk_history_ticket FOREIGN KEY (ticket_id)
        REFERENCES queue_tickets (ticket_id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_history_user FOREIGN KEY (changed_by)
        REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- 8. notifications (email / in-app; optional external service)
-- ------------------------------------------------------------
CREATE TABLE notifications (
    notification_id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    user_id         INT UNSIGNED NOT NULL,
    ticket_id       INT UNSIGNED NULL,
    channel         ENUM('in_app','email') NOT NULL DEFAULT 'in_app',
    subject         VARCHAR(150) NULL,
    message         VARCHAR(500) NOT NULL,
    status          ENUM('pending','sent','failed','read') NOT NULL DEFAULT 'pending',
    created_at      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    sent_at         DATETIME NULL,
    PRIMARY KEY (notification_id),
    KEY idx_notif_user (user_id, status),
    CONSTRAINT fk_notif_user FOREIGN KEY (user_id)
        REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_notif_ticket FOREIGN KEY (ticket_id)
        REFERENCES queue_tickets (ticket_id) ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- 9. password_resets (authentication support)
-- ------------------------------------------------------------
CREATE TABLE password_resets (
    reset_id   INT UNSIGNED NOT NULL AUTO_INCREMENT,
    user_id    INT UNSIGNED NOT NULL,
    token_hash VARCHAR(255) NOT NULL,
    expires_at DATETIME NOT NULL,
    used       TINYINT(1) NOT NULL DEFAULT 0,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (reset_id),
    KEY idx_reset_user (user_id),
    CONSTRAINT fk_reset_user FOREIGN KEY (user_id)
        REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;

-- ------------------------------------------------------------
-- 10. audit_logs (security / activity logging)
-- ------------------------------------------------------------
CREATE TABLE audit_logs (
    log_id      BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    user_id     INT UNSIGNED NULL,
    action      VARCHAR(80) NOT NULL,
    entity_type VARCHAR(40) NULL,
    entity_id   INT UNSIGNED NULL,
    ip_address  VARCHAR(45) NULL,
    created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (log_id),
    KEY idx_audit_user (user_id),
    CONSTRAINT fk_audit_user FOREIGN KEY (user_id)
        REFERENCES users (user_id) ON UPDATE CASCADE ON DELETE SET NULL
) ENGINE=InnoDB;

-- ============================================================
-- VIEWS
-- ============================================================

-- Live queue for a business: position among active tickets
CREATE OR REPLACE VIEW v_live_queue AS
SELECT
    t.ticket_id,
    t.business_id,
    t.queue_date,
    t.ticket_number,
    t.status,
    u.full_name AS customer_name,
    s.service_name,
    s.duration_minutes,
    t.joined_at,
    (SELECT COUNT(*)
       FROM queue_tickets q
      WHERE q.business_id = t.business_id
        AND q.queue_date  = t.queue_date
        AND q.status IN ('waiting','called','in_service')
        AND q.ticket_id < t.ticket_id) + 1 AS queue_position
FROM queue_tickets t
JOIN users u    ON u.user_id = t.customer_id
JOIN services s ON s.service_id = t.service_id
WHERE t.status IN ('waiting','called','in_service');

-- Daily summary per business
CREATE OR REPLACE VIEW v_daily_summary AS
SELECT
    business_id,
    queue_date,
    COUNT(*) AS total_tickets,
    SUM(status = 'completed') AS completed,
    SUM(status = 'cancelled') AS cancelled,
    SUM(status = 'no_show')   AS no_shows
FROM queue_tickets
GROUP BY business_id, queue_date;

-- ============================================================
-- TRIGGERS
-- ============================================================
DELIMITER $$

-- Auto-assign the next daily ticket number per business
CREATE TRIGGER trg_ticket_before_insert
BEFORE INSERT ON queue_tickets
FOR EACH ROW
BEGIN
    DECLARE next_no SMALLINT UNSIGNED;
    IF NEW.queue_date IS NULL THEN
        SET NEW.queue_date = CURDATE();
    END IF;
    SELECT COALESCE(MAX(ticket_number), 0) + 1 INTO next_no
      FROM queue_tickets
     WHERE business_id = NEW.business_id
       AND queue_date  = NEW.queue_date;
    SET NEW.ticket_number = next_no;
END$$

-- Log every status change automatically
CREATE TRIGGER trg_ticket_after_update
AFTER UPDATE ON queue_tickets
FOR EACH ROW
BEGIN
    IF OLD.status <> NEW.status THEN
        INSERT INTO ticket_status_history (ticket_id, old_status, new_status, changed_by)
        VALUES (NEW.ticket_id, OLD.status, NEW.status, NEW.handled_by);
    END IF;
END$$

DELIMITER ;

-- ============================================================
-- SEED DATA
-- ============================================================
INSERT INTO roles (role_name, description) VALUES
    ('admin',    'System administrator'),
    ('business', 'Barbershop/salon owner or staff'),
    ('customer', 'Customer joining queues');

-- Demo passwords are placeholders; generate real hashes with PHP password_hash()
INSERT INTO users (role_id, full_name, email, phone, index_number, password_hash) VALUES
    (1, 'System Admin',   'admin@queueless.com',    '0205070080', NULL,       '$2y$10$REPLACE_WITH_REAL_HASH_ADMIN'),
    (2, 'Kofi Mensah',    'kofi@sharpcuts.com',     '0240033001', NULL,       '$2y$10$REPLACE_WITH_REAL_HASH_OWNER'),
    (3, 'Alisa Asamoah',     'predyalisa@gmail.com',        '0559520520', 'IDX-0001', '$2y$10$REPLACE_WITH_REAL_HASH_CUST1'),
    (3, 'Yaw Boateng',    'yawb@gmail.com',        '02700447003', 'IDX-0002', '$2y$10$REPLACE_WITH_REAL_HASH_CUST2');

INSERT INTO businesses (owner_id, business_name, business_type, description, location, city, phone, queue_status) VALUES
    (2, 'Sharp Cuts Barbershop', 'barbershop', 'Fresh cuts near campus', 'Campus Gate Road', 'Kumasi', '0240000001', 'open');

INSERT INTO business_staff (business_id, user_id, position) VALUES
    (1, 2, 'Owner / Head Barber');

INSERT INTO services (business_id, service_name, description, price, duration_minutes) VALUES
    (1, 'Haircut',        'Standard haircut',       20.00, 30),
    (1, 'Haircut + Beard','Haircut with beard trim', 30.00, 45),
    (1, 'Kids Cut',       'Haircut for children',    15.00, 20);

INSERT INTO queue_tickets (business_id, service_id, customer_id, queue_date, ticket_number, estimated_wait_minutes) VALUES
    (1, 1, 3, CURDATE(), 0, 0),
    (1, 2, 4, CURDATE(), 0, 30);

-- Quick check
-- SELECT * FROM v_live_queue;
