# M2 — Database views

The five names and requirements below are taken from the original S4 scenario catalog. Implemented in `sql/04_views.sql`; verification is in `sql/20_view_tests.sql`. Actual execution evidence is recorded by the integration runner in `docs/M2_Integration_Test_Results.md` and `docs/evidence/m2/`.

| View | Grain | Definition / expected evidence |
|---|---|---|
| v_seat_availability | One performance | Inventory capacity and separate HELD, SOLD, BLOCKED, AVAILABLE counts; almost_sold_out is true at SOLD / capacity ≥ 90% (not merely unavailable). Exact performance keys, independent counts, capacity sum and equality with seats_remaining are checked; exactly three seeded performances meet the boundary. |
| v_open_bookings | One open booking | HELD or CONFIRMED with start_time strictly later than the current local time in Türkiye. Its row count is time-dependent, not hard-coded. The single base table and correlated predicate permit automatic updates; WITH CASCADED CHECK OPTION rejects a status change out of the view. |
| v_monthly_sales | One calendar month | 2026 calendar plus months with recorded activity outside 2026, if any. Net sales = payments − refunds, and confirmed-booking counts and values are grouped by confirmation date. Independent date-range sums test the output. |
| v_booking_balance | One booking | total_amount, paid, refunded, outstanding = total_amount − paid + refunded. This is an accounting difference against net receipts, not an assertion that cancelled/expired bookings are collectible. Separate aggregates avoid multiplication when payments/refunds have multiple rows. |
| v_organizer_directory | One organizer | organizer_id, name, email, phone; no commission_rate or contract_fee, as required by BR12. Exact projection and absence of both confidential columns are checked. |

## Test design

The test checks exact performance and booking keys with bidirectional EXCEPT ALL, calculated values against independently aggregated base-table data, the 90% threshold, monthly totals, and the safe organizer projection. It temporarily splits a payment and refund into two records each without changing their sums, then tests the booking balance. A seeded HELD booking is made visible by temporarily moving its performance into the future, allowing reproducible testing after the 2026 calendar ends. Updating held_at through the view must succeed, while changing status to CANCELLED must fail with SQLSTATE 44000. Moving the performance into the past must exclude the same booking key. All changes roll back.

## Security and limitations

The organizer view does not expose confidential contract columns. It is not a substitute for role privileges: grants/revokes, audit access, balance-changing procedures and other write-time business-rule enforcement belong to the Final milestone. An open HELD row is filtered by stored status and performance time, as the catalog specifies; automated expiration is not introduced by this view. The update demonstration runs as the database owner in a controlled test transaction, not as an authorized production booking API. No confidential fields or password are printed by the views.
