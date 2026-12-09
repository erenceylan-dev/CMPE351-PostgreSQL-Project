# M2 - Realistic Sample Data Generation

## Implementation Information

- Project: CMPE 351 - PostgreSQL Database Project
- Scenario: S4 - Event Ticketing (Ladin Tickets)
- Initial implementation: 8 December 2026
- Last verification: 9 December 2026
- PostgreSQL Version: 17.12
- Original database: ladin_tickets
- Updated verification database: ladin_tickets_m2_verify
- Schema: ticket

## Implemented Files

- sql/06_seed.sql
- sql/20_seed_data_tests.sql

## Actual Record Counts

| Table | Required Minimum | Actual |
|---|---:|---:|
| venue | 6 | 6 |
| hall | 12 | 12 |
| section | - | 48 |
| seat | 2500 | 2880 |
| ticket_category | 4 | 4 |
| organizer | 10 | 10 |
| event | 40 | 40 |
| concert | - | 13 |
| theatre_play | - | 14 |
| film_screening | - | 13 |
| performance | 120 | 120 |
| price_list | - | 480 |
| customer | 300 | 300 |
| staff | 30 | 30 |
| booking | 400 | 960 |
| booking_line | 1200 | 2880 |
| payment | 350 | 900 |
| refund | 30 | 30 |
| promo_code | 10 | 10 |
| promo_redemption | 80 | 100 |
| check_in | 600 | 1500 |
| usher_assignment | 150 | 240 |
| seat_status | - | 28800 |
| seat_status_history | - | 34680 |
| audit_log | - | 0 |

Total verified database records: 74070

All minimum record requirements are satisfied.

## Temporal and Geographic Coverage

- All twelve months of 2026 are represented.
- Each month contains ten performances.
- Venues are distributed across six cities.
- Customers are distributed across eight cities.
- All three event types are represented.

## Booking Status Distribution

| Status | Actual Count |
|---|---:|
| HELD | 30 |
| CONFIRMED | 370 |
| CHECKED_IN | 500 |
| EXPIRED | 30 |
| CANCELLED | 30 |
| Total | 960 |

## High-Demand Performances

| Performance ID | Capacity | Sold Seats | Sold Percentage |
|---|---:|---:|---:|
| 20 | 240 | 216 | 90.00% |
| 10 | 240 | 216 | 90.00% |
| 28 | 240 | 216 | 90.00% |

Three performances meet the required minimum
sold-seat percentage of 90%.

## Data Verification Results

| Verification | Result |
|---|---|
| Minimum record counts (17 checks) | PASS |
| All 12 months covered | PASS |
| City coverage | PASS |
| Booking totals | PASS |
| Payment amounts | PASS |
| Refund amounts | PASS |
| Promotion limits | PASS |
| Promotion validity dates | PASS |
| Booking seat hall consistency | PASS |
| Available seat counters | PASS |
| Latest seat status history | PASS |
| Check-in booking statuses | PASS |
| Three performances at least 90 percent sold | PASS |
| Complete seat coverage | PASS |
| Total and disjoint event data | PASS |

Total checks: 31
Passed: 31
Failed: 0

## Actual PostgreSQL Output

    NOTICE: PASS: 3 performances at least 90 percent sold
    NOTICE: PASS: Complete seat coverage
    NOTICE: PASS: Total and disjoint event data
    NOTICE: SUCCESS: All sample data tests passed
    DO

## Data Generation Decisions

- Each hall contains four sections and 240 seats.
- Each booking contains three ticket lines.
- Ticket prices depend on category and performance month.
- Selected performances between May and August receive a seasonal discount of 100 TRY.
- Booking statuses are distributed to include confirmed December bookings.
- Booking totals include promotional discounts.
- Service fee is 10 TRY per ticket.
- VAT is calculated at 20 percent.
- Cancelled paid bookings include refund records.
- Seat histories reflect the generated booking states.
- Customers without bookings are included.
- Late check-ins and high-demand performances are included.
- All generated customer information is synthetic.

## Sample Data Improvements - 9 December 2026

The seed script was improved during the implementation
of SQL queries Q01-Q10.

- Redistributed 15 confirmed and 15 expired bookings.
- Added seasonal performance price discounts.
- Generated 45 sold seats for December performances.
- Preserved all minimum record requirements.
- Preserved the original development database.
- Verified the updated seed in a separate database.
- Passed all 31 sample data verification checks.
- Successfully executed SQL queries Q01-Q10.

December usher coverage now includes both covered
sections and staffing shortages.

Price comparisons now include both zero and positive
differences between premiere and minimum prices.

See docs/M2_SQL_Queries_01_10.md for detailed results.

## Reproduction

Execute the following scripts on PostgreSQL 17:

1. sql/00_reset.sql
2. sql/01_schema.sql
3. sql/06_seed.sql
4. sql/20_seed_data_tests.sql

Use ON_ERROR_STOP=1 during script execution.

The reset script must only be used in a development
environment because it removes existing ticket data.

## Limitations and Remaining Work

The dataset uses a fixed synthetic reference date
for held bookings.

The audit_log table remains empty until audit triggers
are implemented.

SQL queries Q01-Q10 have been implemented and executed successfully. Queries Q11-Q20, views, functions, procedures, triggers, advanced business rule enforcement, concurrency and security remain subsequent development tasks.

Passing the sample data checks does not imply that
all future invalid database operations are prevented.

## Conclusion

Sample data generation was completed successfully
on PostgreSQL 17.12.

A total of 74070 database records were verified.

All 31 sample data verification checks passed.

The original M1 submission remains unchanged.