-- CMPE 351 - Final Index Optimization
-- S4 Event Ticketing

BEGIN;

-- Foreign-key indexes

CREATE INDEX IF NOT EXISTS idx_history_seat_id
    ON ticket.seat_status_history (seat_id);

CREATE INDEX IF NOT EXISTS idx_booking_customer
    ON ticket.booking (customer_id);

CREATE INDEX IF NOT EXISTS idx_booking_performance
    ON ticket.booking (performance_id);

CREATE INDEX IF NOT EXISTS idx_promo_redemption_promo
    ON ticket.promo_redemption (promo_code_id);

CREATE INDEX IF NOT EXISTS idx_payment_booking
    ON ticket.payment (booking_id);

CREATE INDEX IF NOT EXISTS idx_refund_booking
    ON ticket.refund (booking_id);

-- Composite index
-- Performance equality filter comes first,
-- followed by chronological ordering columns.

CREATE INDEX IF NOT EXISTS idx_history_performance_time
    ON ticket.seat_status_history (
        performance_id, changed_at, history_id
    );

-- Partial index
-- Includes only blocked seat history entries.

CREATE INDEX IF NOT EXISTS idx_history_blocked
    ON ticket.seat_status_history (
        performance_id, changed_at DESC
    )
    WHERE new_status = 'BLOCKED';

-- Expression index
-- Matches calendar-day queries on timestamp values.

CREATE INDEX IF NOT EXISTS idx_history_calendar_day
    ON ticket.seat_status_history ((changed_at::date));

COMMIT;

ANALYZE ticket.seat_status_history;
ANALYZE ticket.booking;
ANALYZE ticket.promo_redemption;
ANALYZE ticket.payment;
ANALYZE ticket.refund;

\echo SUCCESS: All required index types installed.