-- Final: least-privilege roles and BR12 (run as the dedicated build administrator).
\set ON_ERROR_STOP on
BEGIN;
SET LOCAL search_path = pg_catalog, ticket, pg_temp;
DO $$
DECLARE n text; is_login boolean; r record;
BEGIN
  FOREACH n IN ARRAY ARRAY['ticket_admin','box_office_clerk','door_staff','event_planner',
      'finance_officer','marketing_officer','auditor','ticket_routine_owner',
      'ticket_demo_clerk','ticket_demo_door'] LOOP
    is_login := n IN ('ticket_demo_clerk','ticket_demo_door');
    SELECT * INTO r FROM pg_roles WHERE rolname=n;
    IF NOT FOUND THEN
      EXECUTE format('CREATE ROLE %I %s NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS INHERIT',
         n, CASE WHEN is_login THEN 'LOGIN' ELSE 'NOLOGIN' END);
    ELSIF r.rolsuper OR r.rolcreatedb OR r.rolcreaterole OR r.rolreplication
      OR r.rolbypassrls OR r.rolcanlogin IS DISTINCT FROM is_login THEN
      RAISE EXCEPTION 'Existing role % has unsafe attributes; inspect cluster roles',n;
    END IF;
    IF EXISTS (SELECT 1 FROM pg_auth_members m JOIN pg_roles x ON x.oid=m.member
      JOIN pg_roles y ON y.oid=m.roleid WHERE x.rolname=n
        AND NOT ((n='ticket_demo_clerk' AND y.rolname='box_office_clerk' AND NOT m.admin_option)
          OR (n='ticket_demo_door' AND y.rolname='door_staff' AND NOT m.admin_option))) THEN
      RAISE EXCEPTION 'Unexpected role membership for %',n;
    END IF;
  END LOOP;
  IF EXISTS (SELECT 1 FROM pg_auth_members m JOIN pg_roles pr ON pr.oid=m.roleid
     WHERE pr.rolname='ticket_routine_owner') THEN
    RAISE EXCEPTION 'Routine owner must have no members';
  END IF;
END $$;
GRANT box_office_clerk TO ticket_demo_clerk;
GRANT door_staff TO ticket_demo_door;

CREATE TABLE IF NOT EXISTS ticket.staff_login_map (
    login_name name PRIMARY KEY,
    staff_id integer NOT NULL UNIQUE REFERENCES ticket.staff(staff_id)
);
INSERT INTO ticket.staff_login_map(login_name,staff_id)
SELECT 'ticket_demo_clerk', min(staff_id) FROM ticket.staff WHERE staff_role='BOX_OFFICE_CLERK'
HAVING count(*)>0 ON CONFLICT (login_name) DO NOTHING;
INSERT INTO ticket.staff_login_map(login_name,staff_id)
SELECT 'ticket_demo_door', min(staff_id) FROM ticket.staff WHERE staff_role='DOOR_STAFF'
HAVING count(*)>0 ON CONFLICT (login_name) DO NOTHING;

-- Audit rows for organizer updates contain confidential values; never publish them.
CREATE OR REPLACE VIEW ticket.v_audit_redacted AS
SELECT audit_id,table_name,record_key,
  CASE WHEN table_name='organizer' THEN NULL::jsonb ELSE old_values END AS old_values,
  CASE WHEN table_name='organizer' THEN NULL::jsonb ELSE new_values END AS new_values,
  changed_by,changed_at
FROM ticket.audit_log;

CREATE OR REPLACE VIEW ticket.v_door_bookings WITH (security_barrier=true) AS
SELECT b.booking_id, bl.line_no, b.performance_id, bl.seat_id, b.status
FROM ticket.booking b JOIN ticket.booking_line bl USING(booking_id)
JOIN ticket.performance p USING(performance_id)
JOIN ticket.hall h USING(hall_id)
JOIN ticket.staff st ON st.venue_id=h.venue_id AND st.staff_role='DOOR_STAFF'
JOIN ticket.staff_login_map m ON m.staff_id=st.staff_id
WHERE m.login_name=SESSION_USER AND b.status IN ('CONFIRMED','CHECKED_IN');

-- Do not trust a custom GUC as identity for a normal login.
CREATE OR REPLACE PROCEDURE ticket.check_in_ticket(booking_id integer,line_no integer,gate text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog,ticket,pg_temp
AS $$
DECLARE v_staff_id integer;
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname=SESSION_USER AND rolsuper)
    OR pg_has_role(SESSION_USER,'ticket_admin','MEMBER') THEN
    v_staff_id := NULLIF(current_setting('ticket.staff_id',true),'')::integer;
  ELSE
    SELECT m.staff_id INTO v_staff_id FROM ticket.staff_login_map m
    JOIN ticket.staff s USING(staff_id)
    WHERE m.login_name=SESSION_USER AND s.staff_role='DOOR_STAFF';
  END IF;
  IF v_staff_id IS NULL THEN RAISE EXCEPTION 'Door staff context is required' USING ERRCODE='42501'; END IF;
  IF $3 IS NULL OR length(trim($3))=0 THEN RAISE EXCEPTION 'Gate must be specified'; END IF;
  INSERT INTO ticket.check_in(booking_id,line_no,staff_id,gate,checked_in_at)
    VALUES ($1,$2,v_staff_id,$3,clock_timestamp());
END $$;

-- Controlled opening of a new box-office booking.
CREATE OR REPLACE PROCEDURE ticket.open_box_office_booking(IN customer_id integer,
 IN performance_id integer, INOUT booking_id integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog,ticket,pg_temp
AS $$
DECLARE v_staff integer;
BEGIN
  SELECT m.staff_id INTO v_staff FROM ticket.staff_login_map m
  JOIN ticket.staff st USING(staff_id)
  JOIN ticket.hall h ON h.venue_id=st.venue_id
  JOIN ticket.performance p ON p.hall_id=h.hall_id
  WHERE m.login_name=SESSION_USER AND st.staff_role='BOX_OFFICE_CLERK' AND p.performance_id=$2;
  IF v_staff IS NULL THEN RAISE EXCEPTION 'Invalid clerk or venue' USING ERRCODE='42501'; END IF;
  INSERT INTO ticket.booking AS b(customer_id,performance_id,staff_id,channel,held_at)
    VALUES ($1,$2,v_staff,'BOX_OFFICE',clock_timestamp()) RETURNING b.booking_id INTO booking_id;
END $$;

-- Controlled clerk financial operations. Existing triggers enforce limits.
CREATE OR REPLACE PROCEDURE ticket.record_payment(booking_id integer,amount numeric,payment_method text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ticket,pg_temp
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM ticket.booking b WHERE b.booking_id=$1
     AND b.status IN ('CONFIRMED','CHECKED_IN')) THEN
    RAISE EXCEPTION 'Confirmed booking required';
  END IF;
  INSERT INTO ticket.payment(booking_id,amount,payment_method,paid_at)
    VALUES ($1,$2,$3,clock_timestamp());
END $$;

CREATE OR REPLACE PROCEDURE ticket.redeem_promotion(booking_id integer,promo_code_id integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,ticket,pg_temp
AS $$
DECLARE v_discount numeric;
BEGIN
  PERFORM 1 FROM ticket.booking b WHERE b.booking_id=$1 AND b.status='HELD' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Held booking required'; END IF;
  SELECT round(sum(bl.ticket_price)*pc.discount_percent/100,2) INTO v_discount
    FROM ticket.booking_line bl CROSS JOIN ticket.promo_code pc
    WHERE bl.booking_id=$1 AND pc.promo_code_id=$2 GROUP BY pc.discount_percent;
  IF v_discount IS NULL THEN RAISE EXCEPTION 'Booking lines and promotion required'; END IF;
  INSERT INTO ticket.promo_redemption(booking_id,promo_code_id,redeemed_at,discount_amount)
    VALUES ($1,$2,clock_timestamp(),v_discount);
END $$;

REVOKE ALL ON SCHEMA ticket FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA ticket FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA ticket FROM PUBLIC;
REVOKE EXECUTE ON ALL ROUTINES IN SCHEMA ticket FROM PUBLIC;
DO $$
DECLARE n text;
BEGIN
  FOREACH n IN ARRAY ARRAY['ticket_admin','box_office_clerk','door_staff','event_planner',
      'finance_officer','marketing_officer','auditor','ticket_routine_owner',
      'ticket_demo_clerk','ticket_demo_door'] LOOP
    EXECUTE format('REVOKE ALL ON SCHEMA ticket FROM %I',n);
    EXECUTE format('REVOKE ALL ON ALL TABLES IN SCHEMA ticket FROM %I',n);
    EXECUTE format('REVOKE ALL ON ALL SEQUENCES IN SCHEMA ticket FROM %I',n);
    EXECUTE format('REVOKE EXECUTE ON ALL ROUTINES IN SCHEMA ticket FROM %I',n);
  END LOOP;
END $$;
GRANT USAGE ON SCHEMA ticket TO ticket_admin,box_office_clerk,door_staff,event_planner,
 finance_officer,marketing_officer,auditor,ticket_routine_owner;
GRANT SELECT ON ALL TABLES IN SCHEMA ticket TO ticket_admin;
GRANT SELECT ON ticket.venue,ticket.hall,ticket.section,ticket.seat,ticket.ticket_category,
 ticket.event,ticket.concert,ticket.theatre_play,ticket.film_screening,ticket.performance,
 ticket.price_list,ticket.v_seat_availability,ticket.v_organizer_directory
 TO box_office_clerk,door_staff,event_planner,finance_officer,marketing_officer,auditor;
GRANT SELECT ON ticket.booking,ticket.booking_line,ticket.customer,ticket.promo_code,
 ticket.promo_redemption,ticket.seat_status,ticket.v_open_bookings,ticket.v_booking_balance
 TO box_office_clerk;
GRANT SELECT ON ticket.v_door_bookings TO door_staff;
GRANT SELECT ON ticket.staff,ticket.usher_assignment TO event_planner;
GRANT UPDATE(price) ON ticket.price_list TO event_planner,ticket_admin;
GRANT UPDATE(title) ON ticket.event TO event_planner,ticket_admin;
GRANT UPDATE(start_time,end_time) ON ticket.performance TO event_planner,ticket_admin;
GRANT INSERT,UPDATE,DELETE ON ticket.usher_assignment TO event_planner,ticket_admin;
GRANT SELECT ON ticket.organizer,ticket.booking,ticket.booking_line,ticket.payment,ticket.refund,
 ticket.audit_log,ticket.v_monthly_sales,ticket.v_booking_balance TO finance_officer;
GRANT UPDATE(commission_rate,contract_fee) ON ticket.organizer TO finance_officer,ticket_admin;
GRANT INSERT ON ticket.payment,ticket.refund TO finance_officer,ticket_admin;
GRANT USAGE ON SEQUENCE ticket.payment_payment_id_seq,ticket.refund_refund_id_seq TO finance_officer,ticket_admin;
GRANT SELECT ON ticket.promo_code,ticket.promo_redemption,ticket.v_monthly_sales TO marketing_officer;
GRANT INSERT ON ticket.promo_code TO marketing_officer,ticket_admin;
GRANT USAGE ON SEQUENCE ticket.promo_code_promo_code_id_seq TO marketing_officer,ticket_admin;
GRANT SELECT ON ticket.booking,ticket.booking_line,ticket.promo_code,ticket.promo_redemption,
 ticket.payment,ticket.refund,ticket.check_in,ticket.staff,ticket.usher_assignment,ticket.seat_status,
 ticket.seat_status_history,ticket.v_monthly_sales,ticket.v_booking_balance,ticket.v_open_bookings,
 ticket.v_audit_redacted TO auditor;

-- Technical role has no login or members. Only the routines below enter it.
GRANT SELECT ON ticket.booking,ticket.booking_line,ticket.seat_status,ticket.seat_status_history,
 ticket.performance,ticket.seat,ticket.section,ticket.hall,ticket.price_list,ticket.event,
 ticket.ticket_category,ticket.check_in,ticket.staff,ticket.staff_login_map,
 ticket.promo_code,ticket.promo_redemption,ticket.payment,ticket.refund TO ticket_routine_owner;
GRANT INSERT,UPDATE ON ticket.booking,ticket.booking_line,ticket.seat_status,
 ticket.seat_status_history,ticket.check_in TO ticket_routine_owner;
GRANT DELETE ON ticket.booking_line TO ticket_routine_owner;
GRANT UPDATE(seats_remaining) ON ticket.performance TO ticket_routine_owner;
GRANT INSERT ON ticket.audit_log,ticket.payment,ticket.promo_redemption TO ticket_routine_owner;
GRANT UPDATE(max_redemptions) ON ticket.promo_code TO ticket_routine_owner;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA ticket TO ticket_routine_owner;
GRANT EXECUTE ON ALL ROUTINES IN SCHEMA ticket TO ticket_routine_owner;
GRANT CREATE ON SCHEMA ticket TO ticket_routine_owner;
ALTER PROCEDURE ticket.hold_seats(integer,integer[]) OWNER TO ticket_routine_owner;
ALTER PROCEDURE ticket.confirm_booking(integer) OWNER TO ticket_routine_owner;
ALTER PROCEDURE ticket.move_booking(integer,integer,integer[]) OWNER TO ticket_routine_owner;
ALTER PROCEDURE ticket.check_in_ticket(integer,integer,text) OWNER TO ticket_routine_owner;
ALTER PROCEDURE ticket.open_box_office_booking(integer,integer,integer) OWNER TO ticket_routine_owner;
ALTER PROCEDURE ticket.record_payment(integer,numeric,text) OWNER TO ticket_routine_owner;
ALTER PROCEDURE ticket.redeem_promotion(integer,integer) OWNER TO ticket_routine_owner;
ALTER FUNCTION ticket.audit_business_changes() OWNER TO ticket_routine_owner;
ALTER FUNCTION ticket.guard_financial_amounts() OWNER TO ticket_routine_owner;
REVOKE CREATE ON SCHEMA ticket FROM ticket_routine_owner;
ALTER PROCEDURE ticket.hold_seats(integer,integer[]) SECURITY DEFINER;
ALTER PROCEDURE ticket.confirm_booking(integer) SECURITY DEFINER;
ALTER PROCEDURE ticket.move_booking(integer,integer,integer[]) SECURITY DEFINER;
ALTER FUNCTION ticket.audit_business_changes() SECURITY DEFINER;
ALTER FUNCTION ticket.guard_financial_amounts() SECURITY DEFINER;
-- Revoke defaults again after owner changes.
REVOKE EXECUTE ON ALL ROUTINES IN SCHEMA ticket FROM PUBLIC;
GRANT EXECUTE ON PROCEDURE ticket.hold_seats(integer,integer[]),ticket.confirm_booking(integer),
 ticket.move_booking(integer,integer,integer[]) TO box_office_clerk,ticket_admin;
GRANT EXECUTE ON PROCEDURE ticket.open_box_office_booking(integer,integer,integer) TO box_office_clerk;
GRANT EXECUTE ON PROCEDURE ticket.record_payment(integer,numeric,text),ticket.redeem_promotion(integer,integer) TO box_office_clerk,ticket_admin;
GRANT EXECUTE ON PROCEDURE ticket.check_in_ticket(integer,integer,text) TO door_staff,ticket_admin;
GRANT EXECUTE ON FUNCTION ticket.seat_map(integer),ticket.booking_total(integer),ticket.promo_uses_left(integer)
 TO box_office_clerk,ticket_admin,auditor;
GRANT EXECUTE ON FUNCTION ticket.promo_uses_left(integer) TO marketing_officer;
COMMIT;
\echo 'SUCCESS: Final security roles and privileges installed.'
