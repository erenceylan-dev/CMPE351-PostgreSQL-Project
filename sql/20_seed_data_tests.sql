-- CMPE 351 - Sample Data Verification
-- Milestone 2 - 8 December 2026

SET search_path TO ticket, public;

DO $$
DECLARE
    v_requirement RECORD;
    actual_count BIGINT;
BEGIN

    -- Minimum required record counts

    FOR v_requirement IN
        SELECT * FROM (VALUES
            ('venue', 6),
            ('hall', 12),
            ('seat', 2500),
            ('ticket_category', 4),
            ('organizer', 10),
            ('event', 40),
            ('performance', 120),
            ('customer', 300),
            ('staff', 30),
            ('booking', 400),
            ('booking_line', 1200),
            ('payment', 350),
            ('refund', 30),
            ('promo_code', 10),
            ('promo_redemption', 80),
            ('check_in', 600),
            ('usher_assignment', 150)
        ) AS requirements(table_name, minimum_count)
    LOOP
        EXECUTE format(
            'SELECT COUNT(*) FROM ticket.%I',
            v_requirement.table_name
        ) INTO actual_count;

        IF actual_count < v_requirement.minimum_count THEN
            RAISE EXCEPTION
                'FAIL: % contains only % records',
                v_requirement.table_name, actual_count;
        END IF;

        RAISE NOTICE 'PASS: % contains % records',
            v_requirement.table_name, actual_count;
    END LOOP;

    -- 1. Verify twelve months of performances.

    IF (
        SELECT COUNT(DISTINCT EXTRACT(MONTH FROM start_time))
        FROM performance
        WHERE start_time >= '2026-01-01'
          AND start_time < '2027-01-01'
    ) <> 12 THEN
        RAISE EXCEPTION 'FAIL: Missing performance months';
    END IF;

    RAISE NOTICE 'PASS: All 12 months covered';

    -- 2. Verify venue and customer city coverage.

    IF (SELECT COUNT(DISTINCT city) FROM venue) < 4
       OR (SELECT COUNT(DISTINCT city) FROM customer) < 8
    THEN
        RAISE EXCEPTION 'FAIL: Insufficient city coverage';
    END IF;

    RAISE NOTICE 'PASS: City coverage';

    -- 3. Verify booking totals.

    IF EXISTS (
        SELECT b.booking_id
        FROM booking b
        JOIN booking_line bl
            ON bl.booking_id = b.booking_id
        LEFT JOIN promo_redemption pr
            ON pr.booking_id = b.booking_id
        GROUP BY
            b.booking_id,
            b.total_amount,
            pr.discount_amount
        HAVING b.total_amount <> ROUND(
            (
                SUM(bl.ticket_price)
                - COALESCE(pr.discount_amount, 0)
                + COUNT(*) * 10
            ) * 1.20, 2
        )
    ) THEN
        RAISE EXCEPTION 'FAIL: Incorrect booking totals';
    END IF;

    RAISE NOTICE 'PASS: Booking totals';

    -- 4. Verify payments do not exceed booking totals.

    IF EXISTS (
        SELECT b.booking_id
        FROM booking b
        JOIN payment p ON p.booking_id = b.booking_id
        GROUP BY b.booking_id, b.total_amount
        HAVING SUM(p.amount) > b.total_amount
    ) THEN
        RAISE EXCEPTION 'FAIL: Excessive payment';
    END IF;

    RAISE NOTICE 'PASS: Payment amounts';

    -- 5. Verify refunds do not exceed payments.

    IF EXISTS (
        SELECT r.booking_id
        FROM refund r
        GROUP BY r.booking_id
        HAVING SUM(r.amount) > (
            SELECT COALESCE(SUM(p.amount), 0)
            FROM payment p
            WHERE p.booking_id = r.booking_id
        )
    ) THEN
        RAISE EXCEPTION 'FAIL: Excessive refund';
    END IF;

    RAISE NOTICE 'PASS: Refund amounts';

    -- 6. Verify promotional redemption limits.

    IF EXISTS (
        SELECT pc.promo_code_id
        FROM promo_code pc
        JOIN promo_redemption pr
            ON pr.promo_code_id = pc.promo_code_id
        GROUP BY pc.promo_code_id, pc.max_redemptions
        HAVING COUNT(*) > pc.max_redemptions
    ) THEN
        RAISE EXCEPTION 'FAIL: Promotion limit exceeded';
    END IF;

    RAISE NOTICE 'PASS: Promotion limits';

    -- 7. Verify promotional validity dates.

    IF EXISTS (
        SELECT 1
        FROM promo_redemption pr
        JOIN promo_code pc
            ON pc.promo_code_id = pr.promo_code_id
        WHERE pr.redeemed_at NOT BETWEEN
            pc.valid_from AND pc.valid_until
    ) THEN
        RAISE EXCEPTION 'FAIL: Invalid promotion date';
    END IF;

    RAISE NOTICE 'PASS: Promotion validity dates';

    -- 8. Verify booking seats belong to the correct hall.

    IF EXISTS (
        SELECT 1
        FROM booking_line bl
        JOIN booking b ON b.booking_id = bl.booking_id
        JOIN performance p
            ON p.performance_id = b.performance_id
        JOIN seat se ON se.seat_id = bl.seat_id
        JOIN section s ON s.section_id = se.section_id
        WHERE s.hall_id <> p.hall_id
    ) THEN
        RAISE EXCEPTION 'FAIL: Incorrect seat hall';
    END IF;

    RAISE NOTICE 'PASS: Booking seat hall consistency';

    -- 9. Verify available seat counters.

    IF EXISTS (
        SELECT p.performance_id
        FROM performance p
        LEFT JOIN seat_status ss
            ON ss.performance_id = p.performance_id
        GROUP BY p.performance_id, p.seats_remaining
        HAVING p.seats_remaining <> COUNT(*)
            FILTER (WHERE ss.status = 'AVAILABLE')
    ) THEN
        RAISE EXCEPTION 'FAIL: Incorrect seat availability';
    END IF;

    RAISE NOTICE 'PASS: Available seat counters';

    -- 10. Verify latest history matches current seat status.

    IF EXISTS (
        SELECT 1
        FROM seat_status ss
        LEFT JOIN LATERAL (
            SELECT h.new_status
            FROM seat_status_history h
            WHERE h.performance_id = ss.performance_id
              AND h.seat_id = ss.seat_id
            ORDER BY h.changed_at DESC, h.history_id DESC
            LIMIT 1
        ) latest ON TRUE
        WHERE ss.status IS DISTINCT FROM latest.new_status
    ) THEN
        RAISE EXCEPTION 'FAIL: Seat history inconsistency';
    END IF;

    RAISE NOTICE 'PASS: Latest seat status history';

    -- 11. Verify check-in booking statuses.

    IF EXISTS (
        SELECT 1
        FROM check_in ci
        JOIN booking b ON b.booking_id = ci.booking_id
        WHERE b.status NOT IN ('CONFIRMED', 'CHECKED_IN')
    ) THEN
        RAISE EXCEPTION 'FAIL: Invalid check-in status';
    END IF;

    RAISE NOTICE 'PASS: Check-in booking statuses';

    -- 12. Verify at least three performances are 90% sold.

    SELECT COUNT(*) INTO actual_count
    FROM (
        SELECT performance_id
        FROM seat_status
        GROUP BY performance_id
        HAVING COUNT(*) FILTER (WHERE status = 'SOLD')
            >= COUNT(*) * 0.90
    ) AS popular_performances;

    IF actual_count < 3 THEN
        RAISE EXCEPTION 'FAIL: Only % popular performances',
            actual_count;
    END IF;

    RAISE NOTICE 'PASS: % performances at least 90 percent sold',
        actual_count;

    -- 13. Verify complete seat coverage.

    IF EXISTS (
        SELECT 1
        FROM performance p
        JOIN section s ON s.hall_id = p.hall_id
        JOIN seat se ON se.section_id = s.section_id
        WHERE NOT EXISTS (
            SELECT 1
            FROM seat_status ss
            WHERE ss.performance_id = p.performance_id
              AND ss.seat_id = se.seat_id
        )
    ) THEN
        RAISE EXCEPTION 'FAIL: Missing seat status records';
    END IF;

    RAISE NOTICE 'PASS: Complete seat coverage';

    -- 14. Verify event specializations.

    IF EXISTS (
        SELECT 1
        FROM event e
        LEFT JOIN concert c ON c.event_id = e.event_id
        LEFT JOIN theatre_play t ON t.event_id = e.event_id
        LEFT JOIN film_screening f ON f.event_id = e.event_id
        WHERE NOT (
            (e.event_type = 'CONCERT'
             AND c.event_id IS NOT NULL
             AND t.event_id IS NULL
             AND f.event_id IS NULL)
            OR
            (e.event_type = 'THEATRE_PLAY'
             AND t.event_id IS NOT NULL
             AND c.event_id IS NULL
             AND f.event_id IS NULL)
            OR
            (e.event_type = 'FILM_SCREENING'
             AND f.event_id IS NOT NULL
             AND c.event_id IS NULL
             AND t.event_id IS NULL)
        )
    ) THEN
        RAISE EXCEPTION 'FAIL: Invalid event specialization';
    END IF;

    RAISE NOTICE 'PASS: Total and disjoint event data';

    RAISE NOTICE 'SUCCESS: All sample data tests passed';

END;
$$;