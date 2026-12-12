-- Run via scripts/verify_m2.ps1, which first creates TEMP views q01_actual,
-- q02_actual, ..., q20_actual directly from the current 10_queries.sql.
-- Independent content checks supplement row-count and Q09/Q14 tests.
DO $$
BEGIN
    IF EXISTS (SELECT event_id FROM event EXCEPT ALL SELECT event_id FROM q01_actual)
       OR EXISTS (SELECT event_id FROM q01_actual EXCEPT ALL SELECT event_id FROM event)
       OR EXISTS (SELECT 1 FROM q01_actual q WHERE q.performance_count<>(SELECT COUNT(*) FROM performance p WHERE p.event_id=q.event_id)
           OR q.tickets_sold<>(SELECT COUNT(*) FROM booking_line l JOIN booking b USING(booking_id) JOIN performance p USING(performance_id) WHERE p.event_id=q.event_id AND b.status IN ('CONFIRMED','CHECKED_IN'))
           OR q.ticket_revenue<>COALESCE((SELECT SUM(l.ticket_price) FROM booking_line l JOIN booking b USING(booking_id) JOIN performance p USING(performance_id) WHERE p.event_id=q.event_id AND b.status IN ('CONFIRMED','CHECKED_IN')),0)) THEN
        RAISE EXCEPTION 'FAIL: Q01 keys or sales values';
    END IF;
    RAISE NOTICE 'PASS: Q01 exact event keys and independently calculated sales';

    IF EXISTS (SELECT performance_id FROM v_seat_availability WHERE available*10<capacity EXCEPT ALL SELECT performance_id FROM q02_actual)
       OR EXISTS (SELECT performance_id FROM q02_actual EXCEPT ALL SELECT performance_id FROM v_seat_availability WHERE available*10<capacity) THEN
        RAISE EXCEPTION 'FAIL: Q02 capacity filter keys';
    END IF;
    RAISE NOTICE 'PASS: Q02 exact almost-sold-out query keys (remaining capacity filter)';

    IF EXISTS (SELECT customer_id FROM q03a_actual EXCEPT ALL SELECT customer_id FROM q03b_actual)
       OR EXISTS (SELECT customer_id FROM q03b_actual EXCEPT ALL SELECT customer_id FROM q03a_actual)
       OR EXISTS ((SELECT customer_id FROM customer EXCEPT SELECT customer_id FROM booking WHERE confirmed_at IS NOT NULL OR status IN ('CONFIRMED','CHECKED_IN')) EXCEPT ALL SELECT customer_id FROM q03a_actual)
       OR EXISTS (SELECT customer_id FROM q03a_actual EXCEPT ALL (SELECT customer_id FROM customer EXCEPT SELECT customer_id FROM booking WHERE confirmed_at IS NOT NULL OR status IN ('CONFIRMED','CHECKED_IN'))) THEN
        RAISE EXCEPTION 'FAIL: Q03 customer key sets';
    END IF;
    RAISE NOTICE 'PASS: Q03A and Q03B match independent customer key set';

    IF EXISTS (SELECT * FROM q04_actual EXCEPT ALL SELECT sales_month,confirmed_bookings,confirmed_booking_value,total_payments,total_refunds,net_sales,average_booking_value FROM v_monthly_sales WHERE month_start>=DATE '2026-01-01' AND month_start<DATE '2027-01-01')
       OR EXISTS (SELECT sales_month,confirmed_bookings,confirmed_booking_value,total_payments,total_refunds,net_sales,average_booking_value FROM v_monthly_sales WHERE month_start>=DATE '2026-01-01' AND month_start<DATE '2027-01-01' EXCEPT ALL SELECT * FROM q04_actual) THEN
        RAISE EXCEPTION 'FAIL: Q04 monthly values';
    END IF;
    RAISE NOTICE 'PASS: Q04 exact monthly results match independently verified view';

    IF EXISTS (SELECT 1 FROM q08_actual) OR EXISTS (SELECT 1 FROM q09_actual) OR EXISTS (SELECT 1 FROM q14_actual) THEN
        RAISE EXCEPTION 'FAIL: Q08, Q09 or Q14 baseline must be empty';
    END IF;
    RAISE NOTICE 'PASS: Q08/Q09/Q14 baseline empty (controlled Q09/Q14 tests run separately)';

    IF EXISTS (SELECT event_id,category_code FROM q10_actual GROUP BY 1,2 HAVING COUNT(*)<>1)
       OR EXISTS (SELECT 1 FROM q10_actual q JOIN ticket_category tc USING(category_code)
            WHERE q.minimum_price IS DISTINCT FROM (SELECT MIN(pl.price) FROM price_list pl JOIN performance p USING(performance_id) WHERE p.event_id=q.event_id AND pl.category_id=tc.category_id)
               OR q.premiere_price IS DISTINCT FROM (SELECT pl.price FROM price_list pl JOIN performance p USING(performance_id) WHERE p.event_id=q.event_id AND pl.category_id=tc.category_id ORDER BY p.start_time,p.performance_id LIMIT 1)
               OR q.price_difference IS DISTINCT FROM q.premiere_price-q.minimum_price)
       OR NOT EXISTS (SELECT 1 FROM q10_actual WHERE price_difference>0) THEN
        RAISE EXCEPTION 'FAIL: Q10 prices or positive price difference';
    END IF;
    RAISE NOTICE 'PASS: Q10 minimum/premiere prices, including nonzero difference';

    IF EXISTS (SELECT city FROM q15a_actual EXCEPT ALL SELECT DISTINCT c.city FROM customer c WHERE NOT EXISTS(SELECT 1 FROM venue v WHERE v.city=c.city))
       OR EXISTS (SELECT DISTINCT c.city FROM customer c WHERE NOT EXISTS(SELECT 1 FROM venue v WHERE v.city=c.city) EXCEPT ALL SELECT city FROM q15a_actual)
       OR EXISTS (SELECT city FROM q15b_actual EXCEPT ALL SELECT DISTINCT c.city FROM customer c JOIN venue v USING(city))
       OR EXISTS (SELECT DISTINCT c.city FROM customer c JOIN venue v USING(city) EXCEPT ALL SELECT city FROM q15b_actual) THEN
        RAISE EXCEPTION 'FAIL: Q15 city sets';
    END IF;
    RAISE NOTICE 'PASS: Q15A and Q15B exact city sets';

    IF (SELECT COUNT(*) FROM q16_actual WHERE aggregation_level='GRAND TOTAL')<>1
       OR NOT EXISTS (SELECT 1 FROM q16_actual WHERE aggregation_level='GRAND TOTAL'
          AND tickets_sold=(SELECT COUNT(*) FROM booking_line l JOIN booking b USING(booking_id) WHERE b.status IN ('CONFIRMED','CHECKED_IN'))
          AND ticket_revenue=(SELECT SUM(l.ticket_price) FROM booking_line l JOIN booking b USING(booking_id) WHERE b.status IN ('CONFIRMED','CHECKED_IN')))
       OR (SELECT COUNT(*) FROM q16_actual WHERE aggregation_level='HALL DETAIL')<>(SELECT COUNT(*) FROM hall)
       OR (SELECT COUNT(*) FROM q16_actual WHERE aggregation_level='VENUE SUBTOTAL')<>(SELECT COUNT(*) FROM venue) THEN
        RAISE EXCEPTION 'FAIL: Q16 rollup totals';
    END IF;
    RAISE NOTICE 'PASS: Q16 independent grand total and rollup levels';

    IF EXISTS (SELECT 1 FROM q19_actual WHERE running_available_seats<0)
       OR EXISTS (SELECT 1 FROM q19_actual q JOIN v_seat_availability a USING(performance_id) WHERE q.running_available_seats>a.capacity)
       OR NOT EXISTS (SELECT 1 FROM (SELECT * FROM q19_actual ORDER BY changed_at DESC,history_id DESC LIMIT 1) q JOIN performance p USING(performance_id) WHERE q.running_available_seats=p.seats_remaining)
       OR EXISTS (SELECT history_id FROM q19_actual EXCEPT ALL SELECT history_id FROM seat_status_history WHERE performance_id=(SELECT performance_id FROM performance ORDER BY start_time,performance_id LIMIT 1))
       OR EXISTS (SELECT history_id FROM seat_status_history WHERE performance_id=(SELECT performance_id FROM performance ORDER BY start_time,performance_id LIMIT 1) EXCEPT ALL SELECT history_id FROM q19_actual) THEN
        RAISE EXCEPTION 'FAIL: Q19 running availability';
    END IF;
    RAISE NOTICE 'PASS: Q19 exact history keys, bounds and final availability';

    IF EXISTS (SELECT booking_id,line_no FROM q20_actual EXCEPT ALL SELECT ci.booking_id,ci.line_no FROM check_in ci JOIN booking b USING(booking_id) JOIN performance p USING(performance_id) WHERE ci.checked_in_at>p.start_time)
       OR EXISTS (SELECT ci.booking_id,ci.line_no FROM check_in ci JOIN booking b USING(booking_id) JOIN performance p USING(performance_id) WHERE ci.checked_in_at>p.start_time EXCEPT ALL SELECT booking_id,line_no FROM q20_actual)
       OR EXISTS (SELECT 1 FROM q20_actual q WHERE q.late_minutes<>ROUND(EXTRACT(EPOCH FROM(q.checked_in_at-q.start_time))/60,2)
          OR q.customer_total_late_check_ins<>(SELECT COUNT(*) FROM check_in ci JOIN booking b USING(booking_id) JOIN performance p USING(performance_id) WHERE b.customer_id=q.customer_id AND ci.checked_in_at>p.start_time)) THEN
        RAISE EXCEPTION 'FAIL: Q20 late ticket keys or values';
    END IF;
    RAISE NOTICE 'PASS: Q20 exact ticket keys, late minutes and customer counts';
END;
$$;
\echo 'SUCCESS: Targeted query content checks passed.'
