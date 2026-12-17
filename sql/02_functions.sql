-- CMPE 351 - Final SQL Functions
-- S4 - Event Ticketing
-- December 17, 2026

BEGIN;

-- Function 1: Seat map for a given performance.

CREATE OR REPLACE FUNCTION ticket.seat_map(
    performance_id INTEGER
)
RETURNS TABLE (
    seat_label TEXT,
    section TEXT,
    category TEXT,
    price NUMERIC(12,2),
    status ticket.seat_state
)
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    v_hall_id INTEGER;
BEGIN
    SELECT p.hall_id
    INTO v_hall_id
    FROM ticket.performance p
    WHERE p.performance_id = $1;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Invalid performance ID: %', $1
            USING ERRCODE = '22023';
    END IF;

    -- Reject incomplete seat maps rather than silently
    -- omitting seats with missing status or price records.

    IF EXISTS (
        SELECT 1
        FROM ticket.section sec
        JOIN ticket.seat s
            ON s.section_id = sec.section_id
        LEFT JOIN ticket.seat_status ss
            ON ss.performance_id = $1
           AND ss.seat_id = s.seat_id
        LEFT JOIN ticket.price_list pl
            ON pl.performance_id = $1
           AND pl.category_id = sec.category_id
        WHERE sec.hall_id = v_hall_id
          AND (
              ss.seat_id IS NULL
              OR pl.category_id IS NULL
          )
    ) THEN
        RAISE EXCEPTION
            'Incomplete seat map for performance %', $1
            USING ERRCODE = '23514';
    END IF;

    RETURN QUERY
    SELECT
        s.row_label || s.seat_number::TEXT,
        sec.name::TEXT,
        tc.category_code::TEXT,
        pl.price,
        ss.status
    FROM ticket.section sec
    JOIN ticket.seat s
        ON s.section_id = sec.section_id
    JOIN ticket.ticket_category tc
        ON tc.category_id = sec.category_id
    JOIN ticket.price_list pl
        ON pl.category_id = sec.category_id
       AND pl.performance_id = $1
    JOIN ticket.seat_status ss
        ON ss.seat_id = s.seat_id
       AND ss.performance_id = $1
    WHERE sec.hall_id = v_hall_id
    ORDER BY sec.section_id, s.row_label, s.seat_number;
END;
$$;


-- Function 2: Calculate booking total independently.
-- BR4 and BR9:
-- (Stored ticket prices - discount + service fee) * 1.20
-- Service fee: 10 TRY per ticket.

CREATE OR REPLACE FUNCTION ticket.booking_total(
    booking_id INTEGER
)
RETURNS NUMERIC(12,2)
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    v_total NUMERIC;
BEGIN
    SELECT ROUND(
        (
            COALESCE(SUM(bl.ticket_price), 0)
            - COALESCE(pr.discount_amount, 0)
            + COUNT(bl.line_no) * 10
        ) * 1.20,
        2
    )
    INTO v_total
    FROM ticket.booking b
    LEFT JOIN ticket.booking_line bl
        ON bl.booking_id = b.booking_id
    LEFT JOIN ticket.promo_redemption pr
        ON pr.booking_id = b.booking_id
    WHERE b.booking_id = $1
    GROUP BY b.booking_id, pr.discount_amount;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Invalid booking ID: %', $1
            USING ERRCODE = '22023';
    END IF;

    RETURN v_total;
END;
$$;


-- Function 3: Remaining promo redemption quota.
-- BR5: count redemption rows, not a stored counter.
-- Date validity is checked separately during redemption.

CREATE OR REPLACE FUNCTION ticket.promo_uses_left(
    promo_code_id INTEGER
)
RETURNS INTEGER
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    v_remaining INTEGER;
BEGIN
    SELECT GREATEST(
        pc.max_redemptions::BIGINT
        - COUNT(pr.booking_id),
        0
    )::INTEGER
    INTO v_remaining
    FROM ticket.promo_code pc
    LEFT JOIN ticket.promo_redemption pr
        ON pr.promo_code_id = pc.promo_code_id
    WHERE pc.promo_code_id = $1
    GROUP BY pc.promo_code_id, pc.max_redemptions;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Invalid promo code ID: %', $1
            USING ERRCODE = '22023';
    END IF;

    RETURN v_remaining;
END;
$$;

COMMIT;