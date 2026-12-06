-- CMPE 351 - PostgreSQL Database Project
-- Scenario: S4 - Event Ticketing (Ladin Tickets)
-- Milestone 1
-- Part B2: Lossless Join Verification

BEGIN;

-- ============================================
-- 1. Original Legacy Export (UNF)
-- ============================================

CREATE TEMP TABLE legacy_sales (
    order_no VARCHAR(20),
    order_date DATE,
    customer_email VARCHAR(150),
    customer_name VARCHAR(100),
    customer_city VARCHAR(100),
    performance_code VARCHAR(20),
    performance_start TIMESTAMP,
    event_code VARCHAR(20),
    event_title VARCHAR(150),
    organizer_name VARCHAR(150),
    hall_code VARCHAR(20),
    venue_city VARCHAR(100),
    seats TEXT,
    category_code VARCHAR(20),
    list_price NUMERIC(10,2),
    paid_price NUMERIC(10,2)
);

-- ============================================
-- 2. Sample Legacy Data
-- ============================================

INSERT INTO legacy_sales VALUES
(
    'O001', '2026-01-05',
    'ahmet@example.com', 'Ahmet Yilmaz', 'Istanbul',
    'P001', '2026-02-15 20:00:00',
    'E001', 'Winter Concert', 'Ladin Music',
    'H001', 'Istanbul',
    'PAR-C12, PAR-C13', 'CAT1', 500.00, 450.00
),
(
    'O002', '2026-01-06',
    'ayse@example.com', 'Ayse Demir', 'Ankara',
    'P001', '2026-02-15 20:00:00',
    'E001', 'Winter Concert', 'Ladin Music',
    'H001', 'Istanbul',
    'PAR-C14', 'CAT1', 500.00, 500.00
),
(
    'O003', '2026-01-10',
    'mehmet@example.com', 'Mehmet Kaya', 'Izmir',
    'P002', '2026-03-10 19:00:00',
    'E002', 'Hamlet', 'Ladin Theatre',
    'H002', 'Ankara',
    'BAL-A01, BAL-A02', 'CAT2', 300.00, 270.00
),
(
    'O004', '2026-01-12',
    'ahmet@example.com', 'Ahmet Yilmaz', 'Istanbul',
    'P003', '2026-04-20 18:00:00',
    'E003', 'Spring Film Festival', 'Ladin Cinema',
    'H003', 'Izmir',
    'VIP-B01', 'VIP', 800.00, 720.00
),
(
    'O005', '2026-01-15',
    'zeynep@example.com', 'Zeynep Celik', 'Bursa',
    'P001', '2026-02-15 20:00:00',
    'E001', 'Winter Concert', 'Ladin Music',
    'H001', 'Istanbul',
    'PAR-C12', 'CAT1', 500.00, 500.00
),
(
    'O004', '2026-01-12',
    'ahmet@example.com', 'Ahmet Yilmaz', 'Istanbul',
    'P003', '2026-04-20 18:00:00',
    'E003', 'Spring Film Festival', 'Ladin Cinema',
    'H003', 'Izmir',
    'BAL-A03', 'CAT2', 300.00, 300.00
);

-- O001 is assumed to be a historical cancelled order.
-- Therefore, PAR-C12 may appear again in O005.
-- Cancellation status is not an attribute of the legacy export.

-- ============================================
-- 3. Convert UNF to First Normal Form
-- ============================================

CREATE TEMP TABLE legacy_sales_1nf AS
SELECT
    order_no,
    order_date,
    customer_email,
    customer_name,
    customer_city,
    performance_code,
    performance_start,
    event_code,
    event_title,
    organizer_name,
    hall_code,
    venue_city,
    TRIM(s.seat_code) AS seat_code,
    category_code,
    list_price,
    paid_price
FROM legacy_sales
CROSS JOIN LATERAL
    UNNEST(STRING_TO_ARRAY(seats, ',')) AS s(seat_code);

ALTER TABLE legacy_sales_1nf
ADD PRIMARY KEY (order_no, seat_code);

-- Display flattened data

SELECT *
FROM legacy_sales_1nf
ORDER BY order_no, seat_code;

-- ============================================
-- 4. Create Normalized BCNF Relations
-- ============================================

CREATE TEMP TABLE legacy_customer (
    customer_email VARCHAR(150) PRIMARY KEY,
    customer_name VARCHAR(100) NOT NULL,
    customer_city VARCHAR(100) NOT NULL
);

CREATE TEMP TABLE legacy_event (
    event_code VARCHAR(20) PRIMARY KEY,
    event_title VARCHAR(150) NOT NULL,
    organizer_name VARCHAR(150) NOT NULL
);

CREATE TEMP TABLE legacy_hall (
    hall_code VARCHAR(20) PRIMARY KEY,
    venue_city VARCHAR(100) NOT NULL
);

CREATE TEMP TABLE legacy_category (
    category_code VARCHAR(20) PRIMARY KEY,
    list_price NUMERIC(10,2) NOT NULL
);

CREATE TEMP TABLE legacy_performance (
    performance_code VARCHAR(20) PRIMARY KEY,
    performance_start TIMESTAMP NOT NULL,
    event_code VARCHAR(20) NOT NULL
        REFERENCES legacy_event(event_code),
    hall_code VARCHAR(20) NOT NULL
        REFERENCES legacy_hall(hall_code)
);

CREATE TEMP TABLE legacy_order (
    order_no VARCHAR(20) PRIMARY KEY,
    order_date DATE NOT NULL,
    customer_email VARCHAR(150) NOT NULL
        REFERENCES legacy_customer(customer_email),
    performance_code VARCHAR(20) NOT NULL
        REFERENCES legacy_performance(performance_code)
);

CREATE TEMP TABLE legacy_order_seat (
    order_no VARCHAR(20) NOT NULL
        REFERENCES legacy_order(order_no),
    seat_code TEXT NOT NULL,
    category_code VARCHAR(20) NOT NULL
        REFERENCES legacy_category(category_code),
    paid_price NUMERIC(10,2) NOT NULL,
    PRIMARY KEY (order_no, seat_code)
);

-- ============================================
-- 5. Populate Normalized Relations
-- ============================================

INSERT INTO legacy_customer
SELECT DISTINCT
    customer_email,
    customer_name,
    customer_city
FROM legacy_sales_1nf;

INSERT INTO legacy_event
SELECT DISTINCT
    event_code,
    event_title,
    organizer_name
FROM legacy_sales_1nf;

INSERT INTO legacy_hall
SELECT DISTINCT
    hall_code,
    venue_city
FROM legacy_sales_1nf;

INSERT INTO legacy_category
SELECT DISTINCT
    category_code,
    list_price
FROM legacy_sales_1nf;

INSERT INTO legacy_performance
SELECT DISTINCT
    performance_code,
    performance_start,
    event_code,
    hall_code
FROM legacy_sales_1nf;

INSERT INTO legacy_order
SELECT DISTINCT
    order_no,
    order_date,
    customer_email,
    performance_code
FROM legacy_sales_1nf;

INSERT INTO legacy_order_seat
SELECT DISTINCT
    order_no,
    seat_code,
    category_code,
    paid_price
FROM legacy_sales_1nf;

-- ============================================
-- 6. Reconstruct the Original 1NF Relation
-- ============================================

CREATE TEMP VIEW legacy_reconstructed AS
SELECT
    o.order_no,
    o.order_date,
    c.customer_email,
    c.customer_name,
    c.customer_city,
    p.performance_code,
    p.performance_start,
    e.event_code,
    e.event_title,
    e.organizer_name,
    h.hall_code,
    h.venue_city,
    os.seat_code,
    cat.category_code,
    cat.list_price,
    os.paid_price
FROM legacy_order_seat os
JOIN legacy_order o
    ON os.order_no = o.order_no
JOIN legacy_customer c
    ON o.customer_email = c.customer_email
JOIN legacy_performance p
    ON o.performance_code = p.performance_code
JOIN legacy_event e
    ON p.event_code = e.event_code
JOIN legacy_hall h
    ON p.hall_code = h.hall_code
JOIN legacy_category cat
    ON os.category_code = cat.category_code;
    
-- ============================================
-- Negative Test: Intentional Source Data Change
-- ============================================

UPDATE legacy_sales_1nf
SET paid_price = 451.00
WHERE order_no = 'O001'
  AND seat_code = 'PAR-C12';

-- ============================================
-- 7. Row Count Verification
-- ============================================

SELECT
    'Original UNF rows' AS description,
    COUNT(*) AS row_count
FROM legacy_sales

UNION ALL

SELECT
    'Flattened 1NF rows',
    COUNT(*)
FROM legacy_sales_1nf

UNION ALL

SELECT
    'Reconstructed rows',
    COUNT(*)
FROM legacy_reconstructed;

-- ============================================
-- 8. Lossless Join Verification
-- ============================================

-- Test 1: Check for missing rows
-- Expected result: 0 rows

SELECT *
FROM legacy_sales_1nf

EXCEPT ALL

SELECT *
FROM legacy_reconstructed;

-- Test 2: Check for extra rows
-- Expected result: 0 rows

SELECT *
FROM legacy_reconstructed

EXCEPT ALL

SELECT *
FROM legacy_sales_1nf;

-- ============================================
-- 9. Automated PASS / FAIL Verification
-- ============================================

DO $$
BEGIN

    IF EXISTS (
        SELECT *
        FROM legacy_sales_1nf

        EXCEPT ALL

        SELECT *
        FROM legacy_reconstructed
    ) THEN

        RAISE EXCEPTION
            'FAIL: Missing rows after reconstruction';

    END IF;

    IF EXISTS (
        SELECT *
        FROM legacy_reconstructed

        EXCEPT ALL

        SELECT *
        FROM legacy_sales_1nf
    ) THEN

        RAISE EXCEPTION
            'FAIL: Extra rows after reconstruction';

    END IF;

    RAISE NOTICE
        'PASS: Decomposition is lossless for the sample data';

END;
$$;

-- ============================================
-- 10. Display Normalized Table Counts
-- ============================================

SELECT 'legacy_customer' AS table_name,
       COUNT(*) AS row_count
FROM legacy_customer

UNION ALL
SELECT 'legacy_event', COUNT(*) FROM legacy_event

UNION ALL
SELECT 'legacy_hall', COUNT(*) FROM legacy_hall

UNION ALL
SELECT 'legacy_category', COUNT(*) FROM legacy_category

UNION ALL
SELECT 'legacy_performance', COUNT(*) FROM legacy_performance

UNION ALL
SELECT 'legacy_order', COUNT(*) FROM legacy_order

UNION ALL
SELECT 'legacy_order_seat', COUNT(*) FROM legacy_order_seat;

-- Remove all temporary verification objects.

ROLLBACK;