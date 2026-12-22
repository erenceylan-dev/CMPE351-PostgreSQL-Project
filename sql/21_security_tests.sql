-- Final: actual positive/negative authorization and identity tests.
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL search_path=pg_catalog,ticket,pg_temp;

SET ROLE ticket_admin;
SELECT commission_rate,contract_fee FROM ticket.organizer LIMIT 1;
DO $$ BEGIN
 RAISE NOTICE 'PASS: ticket_admin allowed operation';
 BEGIN
  EXECUTE 'UPDATE ticket.seat_status SET status=status WHERE false';
  RAISE EXCEPTION 'FAIL: ticket_admin forbidden operation 1 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: ticket_admin forbidden operation 1 rejected (42501)';
 END;
END $$;
RESET ROLE;

SET ROLE box_office_clerk;
SELECT booking_id FROM ticket.v_open_bookings LIMIT 1;
DO $$ BEGIN
 RAISE NOTICE 'PASS: box_office_clerk allowed operation';
 BEGIN
  EXECUTE 'UPDATE ticket.booking SET total_amount=0 WHERE false';
  RAISE EXCEPTION 'FAIL: box_office_clerk forbidden operation 1 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: box_office_clerk forbidden operation 1 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT commission_rate FROM ticket.organizer';
  RAISE EXCEPTION 'FAIL: box_office_clerk forbidden operation 2 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: box_office_clerk forbidden operation 2 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT contract_fee FROM ticket.organizer';
  RAISE EXCEPTION 'FAIL: box_office_clerk forbidden operation 3 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: box_office_clerk forbidden operation 3 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT old_values FROM ticket.audit_log';
  RAISE EXCEPTION 'FAIL: box_office_clerk forbidden operation 4 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: box_office_clerk forbidden operation 4 rejected (42501)';
 END;
END $$;
RESET ROLE;

SET ROLE door_staff;
SELECT * FROM ticket.v_door_bookings LIMIT 1;
DO $$ BEGIN
 RAISE NOTICE 'PASS: door_staff allowed operation';
 BEGIN
  EXECUTE 'INSERT INTO ticket.check_in(booking_id,line_no,staff_id,gate) VALUES (-1,1,-1,''D'')';
  RAISE EXCEPTION 'FAIL: door_staff forbidden operation 1 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: door_staff forbidden operation 1 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT commission_rate FROM ticket.organizer';
  RAISE EXCEPTION 'FAIL: door_staff forbidden operation 2 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: door_staff forbidden operation 2 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT contract_fee FROM ticket.organizer';
  RAISE EXCEPTION 'FAIL: door_staff forbidden operation 3 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: door_staff forbidden operation 3 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT old_values FROM ticket.audit_log';
  RAISE EXCEPTION 'FAIL: door_staff forbidden operation 4 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: door_staff forbidden operation 4 rejected (42501)';
 END;
END $$;
RESET ROLE;

SET ROLE event_planner;
UPDATE ticket.price_list SET price=price+1 WHERE (performance_id,category_id)=(SELECT performance_id,category_id FROM ticket.price_list ORDER BY 1,2 LIMIT 1);
DO $$ BEGIN
 RAISE NOTICE 'PASS: event_planner allowed operation';
 BEGIN
  EXECUTE 'UPDATE ticket.booking SET total_amount=0 WHERE false';
  RAISE EXCEPTION 'FAIL: event_planner forbidden operation 1 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: event_planner forbidden operation 1 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT commission_rate FROM ticket.organizer';
  RAISE EXCEPTION 'FAIL: event_planner forbidden operation 2 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: event_planner forbidden operation 2 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT contract_fee FROM ticket.organizer';
  RAISE EXCEPTION 'FAIL: event_planner forbidden operation 3 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: event_planner forbidden operation 3 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT old_values FROM ticket.audit_log';
  RAISE EXCEPTION 'FAIL: event_planner forbidden operation 4 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: event_planner forbidden operation 4 rejected (42501)';
 END;
END $$;
RESET ROLE;

SET ROLE finance_officer;
UPDATE ticket.organizer SET contract_fee=contract_fee+1 WHERE organizer_id=(SELECT min(organizer_id) FROM ticket.organizer);
DO $$ BEGIN
 RAISE NOTICE 'PASS: finance_officer allowed operation';
 BEGIN
  EXECUTE 'UPDATE ticket.seat_status SET status=status WHERE false';
  RAISE EXCEPTION 'FAIL: finance_officer forbidden operation 1 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: finance_officer forbidden operation 1 rejected (42501)';
 END;
END $$;
RESET ROLE;

SET ROLE marketing_officer;
INSERT INTO ticket.promo_code(code,discount_percent,valid_from,valid_until,max_redemptions) VALUES ('SECURITY_TEST',10,current_timestamp,current_timestamp+interval '1 day',1);
DO $$ BEGIN
 RAISE NOTICE 'PASS: marketing_officer allowed operation';
 BEGIN
  EXECUTE 'UPDATE ticket.booking SET total_amount=0 WHERE false';
  RAISE EXCEPTION 'FAIL: marketing_officer forbidden operation 1 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: marketing_officer forbidden operation 1 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT commission_rate FROM ticket.organizer';
  RAISE EXCEPTION 'FAIL: marketing_officer forbidden operation 2 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: marketing_officer forbidden operation 2 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT contract_fee FROM ticket.organizer';
  RAISE EXCEPTION 'FAIL: marketing_officer forbidden operation 3 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: marketing_officer forbidden operation 3 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT old_values FROM ticket.audit_log';
  RAISE EXCEPTION 'FAIL: marketing_officer forbidden operation 4 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: marketing_officer forbidden operation 4 rejected (42501)';
 END;
END $$;
RESET ROLE;

SET ROLE auditor;
SELECT * FROM ticket.v_audit_redacted LIMIT 1;
DO $$ BEGIN
 RAISE NOTICE 'PASS: auditor allowed operation';
 BEGIN
  EXECUTE 'UPDATE ticket.v_open_bookings SET total_amount=0 WHERE false';
  RAISE EXCEPTION 'FAIL: auditor forbidden operation 1 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: auditor forbidden operation 1 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT commission_rate FROM ticket.organizer';
  RAISE EXCEPTION 'FAIL: auditor forbidden operation 2 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: auditor forbidden operation 2 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT contract_fee FROM ticket.organizer';
  RAISE EXCEPTION 'FAIL: auditor forbidden operation 3 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: auditor forbidden operation 3 rejected (42501)';
 END;
 BEGIN
  EXECUTE 'SELECT old_values FROM ticket.audit_log';
  RAISE EXCEPTION 'FAIL: auditor forbidden operation 4 allowed';
 EXCEPTION WHEN insufficient_privilege THEN
  RAISE NOTICE 'PASS: auditor forbidden operation 4 rejected (42501)';
 END;
 IF NOT EXISTS (SELECT 1 FROM ticket.v_audit_redacted WHERE table_name='organizer') OR EXISTS (SELECT 1 FROM ticket.v_audit_redacted WHERE table_name='organizer' AND (old_values IS NOT NULL OR new_values IS NOT NULL)) THEN RAISE EXCEPTION 'FAIL: audit redaction'; END IF;
 RAISE NOTICE 'PASS: Organizer audit values redacted';
END $$;
RESET ROLE;

-- Real fixture: a seat in the mapped clerk's and door employee's venue.
SELECT p.performance_id AS perf, ss.seat_id AS seat,
       (SELECT min(customer_id) FROM ticket.customer) AS cust
FROM ticket.staff_login_map mc JOIN ticket.staff c ON c.staff_id=mc.staff_id
JOIN ticket.staff_login_map md ON md.login_name='ticket_demo_door'
JOIN ticket.staff d ON d.staff_id=md.staff_id AND d.venue_id=c.venue_id
JOIN ticket.hall h ON h.venue_id=c.venue_id
JOIN ticket.performance p ON p.hall_id=h.hall_id
JOIN ticket.seat_status ss ON ss.performance_id=p.performance_id
WHERE mc.login_name='ticket_demo_clerk' AND ss.status='AVAILABLE'
AND NOT EXISTS (SELECT 1 FROM ticket.seat_status_history sh WHERE sh.performance_id=p.performance_id AND sh.seat_id=ss.seat_id AND sh.changed_at>clock_timestamp())
ORDER BY p.performance_id,ss.seat_id LIMIT 1
\gset
SET SESSION AUTHORIZATION ticket_demo_clerk;
CALL ticket.open_box_office_booking(:cust,:perf,NULL)
\gset
CALL ticket.hold_seats(:booking_id,ARRAY[:seat]);
CALL ticket.confirm_booking(:booking_id);
CALL ticket.record_payment(:booking_id,1.00,'CASH');
RESET SESSION AUTHORIZATION;
SELECT set_config('ticket.security_test_booking', :'booking_id', true);
DO $$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM ticket.booking b JOIN ticket.seat_status ss ON ss.booking_id=b.booking_id
 WHERE b.booking_id=current_setting('ticket.security_test_booking')::integer AND b.status='CONFIRMED' AND ss.status='SOLD') THEN
  RAISE EXCEPTION 'FAIL: clerk controlled procedure';
 END IF;
 RAISE NOTICE 'PASS: Demo clerk opens, holds and confirms through controlled procedures';
END $$;
SET SESSION AUTHORIZATION ticket_demo_door;
SELECT set_config('ticket.staff_id','-2147483648',true);
CALL ticket.check_in_ticket(:booking_id,1,'SEC_TEST');
RESET SESSION AUTHORIZATION;
DO $$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM ticket.check_in ci JOIN ticket.staff_login_map m ON m.staff_id=ci.staff_id
 WHERE ci.booking_id=current_setting('ticket.security_test_booking')::integer AND ci.line_no=1
 AND m.login_name='ticket_demo_door') THEN RAISE EXCEPTION 'FAIL: door identity mapping'; END IF;
 RAISE NOTICE 'PASS: Door check-in uses login mapping, ignores spoofed staff GUC';
 IF EXISTS (SELECT 1 FROM pg_namespace n CROSS JOIN LATERAL aclexplode(COALESCE(n.nspacl,acldefault('n',n.nspowner))) a WHERE n.nspname='ticket' AND a.grantee=0 AND a.privilege_type='USAGE') THEN
   RAISE EXCEPTION 'FAIL: PUBLIC has schema usage';
 END IF;
END $$;
ROLLBACK;
\echo 'SUCCESS: All final security tests passed.'
