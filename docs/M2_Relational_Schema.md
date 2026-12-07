# M2 - Complete Relational Schema Implementation

## Implementation Information

- Project: CMPE 351 - PostgreSQL Database Project
- Scenario: S4 - Event Ticketing (Ladin Tickets)
- Date: 7 December 2026
- PostgreSQL Version: 17.12
- Database: ladin_tickets
- Schema: ticket

## Implemented Files

- sql/01_schema.sql (extended)
- sql/20_seat_uniqueness_tests.sql
- sql/20_relational_schema_tests.sql

## Newly Implemented Tables

1. performance
2. price_list
3. customer
4. staff
5. booking
6. booking_line
7. promo_code
8. promo_redemption
9. payment
10. refund
11. check_in
12. seat_status
13. seat_status_history
14. usher_assignment
15. audit_log

## Database Verification

- Previously implemented tables: 10
- Newly implemented tables: 15
- Total verified tables: 25
- ENUM types: 4
- Schema creation: SUCCESS

## Lecturer Feedback - 7 December 2026

The lecturer requested a comparative test demonstrating
that the same local seat code is valid across different
performances but cannot be duplicated within the same
performance.

The seat_status table uses the following composite
primary key:

    PRIMARY KEY (performance_id, seat_id)

## Comparative Seat Uniqueness Test

| Scenario | Expected | Actual |
|---|---|---|
| Seat A12 in performance 1 | Accepted | PASS |
| Seat A12 in performance 2 | Accepted | PASS |
| Duplicate A12 in performance 1 | Rejected | PASS |

Actual PostgreSQL output:

    NOTICE: PASS: Seat A12 accepted in performance 1
    NOTICE: PASS: Seat A12 accepted in performance 2
    NOTICE: PASS: Duplicate A12 rejected in performance 1
    NOTICE: Violated constraint: pk_seat_status
    NOTICE: SQLSTATE: 23505
    NOTICE: SUCCESS: Comparative seat uniqueness test passed
    DO
    ROLLBACK

The same physical seat can therefore be associated with
multiple performances, while duplicate current seat
status records within one performance are rejected.

## Relational Schema Test Results

| Test | Actual Result |
|---|---|
| Valid relational records accepted | PASS |
| Invalid performance duration rejected | PASS |
| Negative seat count rejected | PASS |
| Negative price rejected | PASS |
| Duplicate customer email rejected | PASS |
| Self supervision rejected | PASS |
| Duplicate booking seat rejected | PASS |
| Invalid promotion discount rejected | PASS |
| Negative payment rejected | PASS |
| Negative refund rejected | PASS |
| Referenced performance protected | PASS |
| Held seat requires booking | PASS |
| Box-office booking requires staff | PASS |

Actual PostgreSQL output:

    NOTICE: SUCCESS: All relational schema tests passed
    DO
    ROLLBACK

## Core Schema Regression Tests

The original core schema tests were executed again
after completing the relational schema.

All eight tests passed without modification.

## Overall Test Summary

| Test Suite | Passed | Failed |
|---|---:|---:|
| Core schema regression | 8 | 0 |
| Comparative seat uniqueness | 3 | 0 |
| Relational schema constraints | 13 | 0 |
| Total | 24 | 0 |

All test transactions were rolled back successfully.

## Reproduction Instructions

Execute the following scripts in the given order
using PostgreSQL 17 and ON_ERROR_STOP=1.

1. sql/00_reset.sql
2. sql/01_schema.sql
3. sql/20_core_schema_tests.sql
4. sql/20_seat_uniqueness_tests.sql
5. sql/20_relational_schema_tests.sql

The reset script must only be used in the development
environment because it removes existing ticket data.

## Remaining Work

- Realistic sample data generation.
- SQL queries 1-20.
- Database views.
- Build script and integration tests.
- Total and disjoint event specialization enforcement.
- Cross-table business rule enforcement.
- Stored functions and procedures.
- Triggers, concurrency, performance and security.

## Conclusion

All 25 relational tables were successfully created
on PostgreSQL 17.12.

All 24 tested scenarios passed.

The lecturer's comparative seat uniqueness test
has been implemented and successfully verified.

The original M1 submission remains unchanged.