-- Content-level verification for all five views. All data edits roll back.
\set ON_ERROR_STOP on
BEGIN;
SET search_path TO ticket, public;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM information_schema.views
        WHERE table_schema='ticket' AND table_name IN
          ('v_seat_availability','v_open_bookings','v_monthly_sales','v_booking_balance','v_organizer_directory')) <> 5 THEN
        RAISE EXCEPTION 'FAIL: Required views';
    END IF;
    RAISE NOTICE 'PASS: All five required views exist';

    IF EXISTS (SELECT performance_id FROM performance EXCEPT ALL SELECT performance_id FROM v_seat_availability)
       OR EXISTS (SELECT performance_id FROM v_seat_availability EXCEPT ALL SELECT performance_id FROM performance) THEN
        RAISE EXCEPTION 'FAIL: Seat availability keys';
    END IF;
    IF EXISTS (
      SELECT 1 FROM v_seat_availability a JOIN performance p USING (performance_id)
      WHERE a.capacity <> (SELECT COUNT(*) FROM section sec JOIN seat s USING(section_id) WHERE sec.hall_id=p.hall_id)
      OR a.held <> (SELECT COUNT(*) FROM seat_status s WHERE s.performance_id=p.performance_id AND s.status='HELD')
      OR a.sold <> (SELECT COUNT(*) FROM seat_status s WHERE s.performance_id=p.performance_id AND s.status='SOLD')
      OR a.blocked <> (SELECT COUNT(*) FROM seat_status s WHERE s.performance_id=p.performance_id AND s.status='BLOCKED')
      OR a.available <> (SELECT COUNT(*) FROM seat_status s WHERE s.performance_id=p.performance_id AND s.status='AVAILABLE')
      OR a.available <> p.seats_remaining OR a.capacity <> a.held+a.sold+a.blocked+a.available
      OR a.almost_sold_out IS DISTINCT FROM (a.capacity>0 AND a.sold::numeric / NULLIF(a.capacity,0)>=0.90)
    ) THEN RAISE EXCEPTION 'FAIL: Seat availability values'; END IF;
    IF (SELECT COUNT(*) FROM v_seat_availability WHERE almost_sold_out) <> 3
       OR NOT EXISTS (SELECT 1 FROM v_seat_availability WHERE almost_sold_out AND sold*10=capacity*9)
       OR NOT EXISTS (SELECT 1 FROM v_seat_availability WHERE NOT almost_sold_out) THEN
        RAISE EXCEPTION 'FAIL: 90 percent boundary';
    END IF;
    RAISE NOTICE 'PASS: Seat availability exact keys, counts and 90 percent boundary';

    IF EXISTS (
       SELECT b.booking_id FROM booking b JOIN performance p USING(performance_id)
       WHERE b.status IN ('HELD','CONFIRMED') AND p.start_time > (CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Istanbul')
       EXCEPT ALL SELECT booking_id FROM v_open_bookings
    ) OR EXISTS (
       SELECT booking_id FROM v_open_bookings EXCEPT ALL
       SELECT b.booking_id FROM booking b JOIN performance p USING(performance_id)
       WHERE b.status IN ('HELD','CONFIRMED') AND p.start_time > (CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Istanbul')
    ) THEN RAISE EXCEPTION 'FAIL: Open booking keys'; END IF;
    RAISE NOTICE 'PASS: Open booking exact keys and time/status filters';

    IF EXISTS (SELECT m::date FROM generate_series(TIMESTAMP '2026-01-01',TIMESTAMP '2026-12-01',INTERVAL '1 month') m
               EXCEPT ALL SELECT month_start FROM v_monthly_sales WHERE month_start >= DATE '2026-01-01' AND month_start < DATE '2027-01-01')
       OR EXISTS (SELECT month_start FROM v_monthly_sales GROUP BY month_start HAVING COUNT(*)<>1) THEN
        RAISE EXCEPTION 'FAIL: Monthly sales keys';
    END IF;
    IF EXISTS (
       SELECT 1 FROM v_monthly_sales m
       WHERE m.total_payments <> COALESCE((SELECT SUM(amount) FROM payment p WHERE p.paid_at>=m.month_start AND p.paid_at<m.month_start+INTERVAL '1 month'),0)
          OR m.total_refunds <> COALESCE((SELECT SUM(amount) FROM refund r WHERE r.refunded_at>=m.month_start AND r.refunded_at<m.month_start+INTERVAL '1 month'),0)
          OR m.net_sales <> m.total_payments-m.total_refunds
          OR m.confirmed_bookings <> (SELECT COUNT(*) FROM booking b WHERE b.status IN ('CONFIRMED','CHECKED_IN') AND b.confirmed_at>=m.month_start AND b.confirmed_at<m.month_start+INTERVAL '1 month')
          OR m.confirmed_booking_value <> COALESCE((SELECT SUM(total_amount) FROM booking b WHERE b.status IN ('CONFIRMED','CHECKED_IN') AND b.confirmed_at>=m.month_start AND b.confirmed_at<m.month_start+INTERVAL '1 month'),0)
          OR m.average_booking_value <> COALESCE((SELECT ROUND(AVG(total_amount),2) FROM booking b WHERE b.status IN ('CONFIRMED','CHECKED_IN') AND b.confirmed_at>=m.month_start AND b.confirmed_at<m.month_start+INTERVAL '1 month'),0)
    ) OR (SELECT SUM(total_payments) FROM v_monthly_sales) <> (SELECT SUM(amount) FROM payment)
      OR (SELECT SUM(total_refunds) FROM v_monthly_sales) <> (SELECT SUM(amount) FROM refund) THEN
       RAISE EXCEPTION 'FAIL: Monthly financial totals';
    END IF;
    RAISE NOTICE 'PASS: Monthly sales keys and independently computed values';

    IF EXISTS (SELECT booking_id FROM booking EXCEPT ALL SELECT booking_id FROM v_booking_balance)
       OR EXISTS (SELECT booking_id FROM v_booking_balance EXCEPT ALL SELECT booking_id FROM booking)
       OR EXISTS (SELECT 1 FROM v_booking_balance v JOIN booking b USING(booking_id)
          WHERE v.total_amount<>b.total_amount OR v.status<>b.status
          OR v.paid<>COALESCE((SELECT SUM(amount) FROM payment p WHERE p.booking_id=b.booking_id),0)
          OR v.refunded<>COALESCE((SELECT SUM(amount) FROM refund r WHERE r.booking_id=b.booking_id),0)
          OR v.outstanding<>v.total_amount-v.paid+v.refunded) THEN
       RAISE EXCEPTION 'FAIL: Booking balance keys or values';
    END IF;
    RAISE NOTICE 'PASS: Booking balance exact keys and independent ledger totals';

    IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='ticket' AND table_name='v_organizer_directory'
         AND column_name IN ('commission_rate','contract_fee'))
       OR (SELECT COUNT(*) FROM information_schema.columns WHERE table_schema='ticket' AND table_name='v_organizer_directory')<>4
       OR EXISTS (SELECT organizer_id,name,email,phone FROM organizer EXCEPT ALL SELECT organizer_id,name,email,phone FROM v_organizer_directory)
       OR EXISTS (SELECT organizer_id,name,email,phone FROM v_organizer_directory EXCEPT ALL SELECT organizer_id,name,email,phone FROM organizer) THEN
       RAISE EXCEPTION 'FAIL: Organizer projection';
    END IF;
    RAISE NOTICE 'PASS: Organizer directory exact values and both confidential columns absent';
END;
$$;

-- Split an existing payment and refund into two each. The same monetary
-- values must remain visible, not four multiplied combinations.
DO $$
DECLARE x record; pay record; ref record; old_balance record;
BEGIN
    SELECT booking_id INTO x FROM v_booking_balance
    WHERE paid>=2 AND refunded>=2 ORDER BY booking_id LIMIT 1;
    IF NOT FOUND THEN RAISE EXCEPTION 'FAIL: No paid/refunded fixture'; END IF;
    SELECT * INTO old_balance FROM v_booking_balance WHERE booking_id=x.booking_id;
    SELECT * INTO pay FROM payment WHERE booking_id=x.booking_id AND amount>=2 ORDER BY payment_id LIMIT 1;
    IF NOT FOUND THEN RAISE EXCEPTION 'FAIL: No splittable payment'; END IF;
    SELECT * INTO ref FROM refund WHERE booking_id=x.booking_id AND amount>=2 ORDER BY refund_id LIMIT 1;
    IF NOT FOUND THEN RAISE EXCEPTION 'FAIL: No splittable refund'; END IF;
    UPDATE refund SET amount=amount-1 WHERE refund_id=ref.refund_id;
    UPDATE payment SET amount=amount-1 WHERE payment_id=pay.payment_id;
    INSERT INTO payment(payment_id,booking_id,amount,payment_method,paid_at) VALUES(-900001,x.booking_id,1,pay.payment_method,pay.paid_at);

    INSERT INTO refund(refund_id,booking_id,amount,refunded_at,reason) VALUES(-900001,x.booking_id,1,ref.refunded_at,ref.reason);
    IF NOT EXISTS (SELECT 1 FROM v_booking_balance v WHERE v.booking_id=x.booking_id AND v.paid=old_balance.paid
          AND v.refunded=old_balance.refunded AND v.outstanding=old_balance.outstanding) THEN
       RAISE EXCEPTION 'FAIL: Multi-payment/refund fan-out';
    END IF;
    RAISE NOTICE 'PASS: Two payments and two refunds do not multiply balance (booking %)', x.booking_id;
END;
$$;

-- Use an existing held booking and temporarily move its performance into
-- the future so the positive test is reproducible even after 2026.
DO $$
DECLARE k integer; perf integer; original_held timestamp; new_held timestamp;
        now_local timestamp := CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Istanbul';
        affected integer; rejected boolean := false;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.views WHERE table_schema='ticket'
       AND table_name='v_open_bookings' AND is_updatable='YES' AND check_option='CASCADED') THEN
        RAISE EXCEPTION 'FAIL: Open booking view is not updatable with check option';
    END IF;
    SELECT booking_id, performance_id, held_at INTO k,perf,original_held
    FROM booking WHERE status='HELD' ORDER BY booking_id LIMIT 1;
    IF NOT FOUND THEN RAISE EXCEPTION 'FAIL: No held booking fixture'; END IF;
    UPDATE performance SET start_time=now_local+INTERVAL '400 days', end_time=now_local+INTERVAL '400 days 2 hours' WHERE performance_id=perf;
    IF NOT EXISTS (SELECT 1 FROM v_open_bookings WHERE booking_id=k) THEN RAISE EXCEPTION 'FAIL: Future held booking not visible'; END IF;
    new_held := original_held + INTERVAL '1 second';
    UPDATE v_open_bookings SET held_at=new_held WHERE booking_id=k;
    GET DIAGNOSTICS affected=ROW_COUNT;
    IF affected<>1 OR NOT EXISTS (SELECT 1 FROM booking WHERE booking_id=k AND held_at=new_held) THEN
       RAISE EXCEPTION 'FAIL: Valid view update';
    END IF;
    RAISE NOTICE 'PASS: Valid update reaches base booking (key %)', k;
    BEGIN
       UPDATE v_open_bookings SET status='CANCELLED' WHERE booking_id=k;
    EXCEPTION WHEN SQLSTATE '44000' THEN
       rejected := true;
    END;
    IF NOT rejected OR NOT EXISTS (SELECT 1 FROM booking WHERE booking_id=k AND status='HELD') THEN
       RAISE EXCEPTION 'FAIL: CHECK OPTION did not reject filter violation';
    END IF;
    RAISE NOTICE 'PASS: WITH CHECK OPTION rejects filter violation (SQLSTATE 44000)';
    UPDATE performance SET start_time=now_local-INTERVAL '400 days', end_time=now_local-INTERVAL '400 days'+INTERVAL '2 hours' WHERE performance_id=perf;
    IF EXISTS (SELECT 1 FROM v_open_bookings WHERE booking_id=k) THEN RAISE EXCEPTION 'FAIL: Started performance is visible'; END IF;
    RAISE NOTICE 'PASS: Started performance excludes the same booking key';
END;
$$;
ROLLBACK;
\echo 'SUCCESS: All view checks passed; changes rolled back.'
