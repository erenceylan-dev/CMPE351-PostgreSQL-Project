# Final - SQL Functions

Date: December 17, 2026

PostgreSQL version: 17.12

## Implemented Functions

| Function | Purpose |
|---|---|
| ticket.seat_map(performance_id) | Returns seat label, section, category, current price and status |
| ticket.booking_total(booking_id) | Calculates booking total using stored ticket prices, discounts, service fees and VAT |
| ticket.promo_uses_left(promo_code_id) | Calculates remaining promotion quota from redemption records |

## Business Rule Coverage

- BR1: Performance-specific seat status retrieval.
- BR4: Historical ticket prices remain independent of current price lists.
- BR5: Remaining promotion quota is calculated from redemption rows.
- BR9: Booking total includes discounts, 10 TRY service fee per ticket and 20 percent VAT.

These functions support business-rule enforcement.
Write-operation enforcement will be implemented through
procedures, constraints and triggers.

## Implementation Decisions

- All functions use SECURITY INVOKER.
- All functions use STABLE volatility.
- Invalid and NULL identifiers raise SQLSTATE 22023.
- Incomplete seat maps raise SQLSTATE 23514.
- Booking totals use the stored discount amount.
- Promotion validity dates are checked separately from quota.
- Promotion quota is never reported below zero.

## Actual Test Results

| Verification | Result |
|---|---|
| All seat maps match expected results | PASS - 28,800 rows |
| Seat map capacity consistency | PASS |
| All booking totals | PASS - 960 bookings |
| Remaining promotion quota | PASS - 10 promo codes |
| Empty booking total | PASS - 0.00 TRY |
| Booking without promotion | PASS - 384.00 TRY |
| Unused promotion quota | PASS |
| Discounted booking total | PASS - 348.00 TRY |
| Exhausted promotion quota | PASS |
| Historical price preservation | PASS |
| Current seat map prices | PASS |
| NULL identifiers (3 checks) | PASS |
| Nonexistent identifiers (3 checks) | PASS |

Total checks: 17
Passed: 17
Failed: 0

## Test Calculation

Two tickets: 100 TRY and 200 TRY.

Without promotion:

    (100 + 200 + 20) * 1.20 = 384.00 TRY

With a 30 TRY discount:

    (100 + 200 - 30 + 20) * 1.20 = 348.00 TRY

## Actual PostgreSQL Output

    ROLLBACK
    SUCCESS: All required SQL function tests passed.
    Exit code: 0

Test changes were rolled back successfully.

## Files

- sql/02_functions.sql
- sql/20_function_tests.sql
- build.sh

The build script includes the function creation script.
A complete clean-build verification will be performed
during final integration testing.

The original M1 and M2 submission tags remain unchanged.


## December 19, 2026 - Lecturer Feedback

An exhausted promotion was tested using a second booking
transaction after consuming its final redemption.

The database trigger enforces promotion validity and
redemption limits under BR5.

| Verification | Actual result |
|---|---|
| Remaining quota before second transaction | 0 |
| Second redemption rejected | PASS |
| SQLSTATE | 23514 |
| Constraint | promo_redemption_limit |
| No partial booking records | PASS |
| Original redemption preserved | PASS |
| Remaining quota after rejection | 0 |

The failed transaction was rolled back through a nested
PL/pgSQL exception block.

Promotion usage is counted from redemption rows.
No separate redemption counter is stored.

The promotion row is locked through an update to serialize
concurrent redemption attempts.

All previous and new function tests passed.

    ROLLBACK
    SUCCESS: All required SQL function tests passed.
    Exit code: 0

Concurrent redemption behavior will be tested separately
during the concurrency experiments.
