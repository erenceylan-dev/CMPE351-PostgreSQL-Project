# Milestone 2 - SQL Queries 11-20 and Validation

## 1. Overview

- Project: Ladin Tickets
- Scenario: S4 - Event Ticketing
- Schema: ticket
- Verification date: 10 December 2026
- PostgreSQL version: 17.12
- Verification database: ladin_tickets_m2_verify

This development session completes queries 11-20
and executes all twenty numbered SQL queries.

## 2. Implementation

The queries are implemented in sql/10_queries.sql.

All reporting queries are executed within a
read-only transaction.

SQL techniques include:

- Self joins
- Aggregate functions
- GROUP BY and HAVING
- Common table expressions
- Relational division using double NOT EXISTS
- EXCEPT and INTERSECT
- ROLLUP
- Conditional aggregation
- Window functions
- Running totals
- ABC revenue classification

## 3. Query Results

| Query | Description | Observed rows |
|---|---|---:|
| Q01 | Event sales summary | 40 |
| Q02 | Almost sold-out performances | 3 |
| Q03A | Customers without confirmed bookings - LEFT JOIN | 20 |
| Q03B | Customers without confirmed bookings - NOT EXISTS | 20 |
| Q04 | Monthly sales statistics | 12 |
| Q05 | Top three events per city | 18 |
| Q06 | Above-average box office clerks | 2 |
| Q07 | Events without recent ticket sales | 20 |
| Q08 | Incorrect booking totals | 0 |
| Q09 | December usher coverage | 3 |
| Q10 | Minimum prices versus premiere prices | 160 |
| Q11 | Staff and supervisors | 30 |
| Q12 | High utilization promotional codes | 10 |
| Q13 | Average booking lead time | 12 |
| Q14 | Complete hall section coverage | 0 |
| Q15A | Customer cities without venues | 2 |
| Q15B | Cities with customers and venues | 6 |
| Q16 | Venue and hall revenue rollup | 19 |
| Q17 | Last-minute ticket sales | 12 |
| Q18 | ABC event revenue classification | 40 |
| Q19 | Running seat availability history | 673 |
| Q20 | Late check-in analysis | 300 |

Twenty numbered queries produce twenty-two result sets
because Q03 and Q15 each contain two implementations
or related result sets.

## 4. Detailed Verification

### Q11 - Staff and Supervisors

- 30 staff members.
- 6 venues.
- 5 staff members per venue.
- Top-level managers have no supervisor.
- Other staff members reference their managers.

### Q12 - Promotional Code Utilization

All ten promotional codes exceed 80 percent utilization.

- Maximum redemptions per code: 12
- Actual redemptions per code: 10
- Remaining redemptions per code: 2
- Utilization: 83.33 percent

### Q13 - Booking Lead Time

All twelve combinations of three event types
and four performance quarters are represented.

Lead time is calculated from held_at to the
scheduled performance start time.

Only confirmed and checked-in bookings are included.

### Q14 - Relational Division

The original sample data returns zero rows.

The coverage analysis identified:

- 12 ushers.
- 24 usher-hall combinations.
- 4 sections per hall.
- 1 distinct assigned section per usher-hall combination.

A separate verification script was created:

sql/20_query14_tests.sql

Negative test:

An usher with incomplete section coverage is excluded.

Result: PASS

Positive test:

Four existing assignments are temporarily redistributed
across four sections of the same hall.

The query identifies:

- Staff ID: 9
- Staff name: USHER 1-1
- Hall ID: 1
- Hall name: Main Hall

Result: PASS

The test transaction is rolled back.

The original sample data is not permanently modified.

### Q15 - City Comparison

EXCEPT returns:

- Adana
- Konya

INTERSECT returns:

- Ankara
- Antalya
- Bursa
- Eskisehir
- Istanbul
- Izmir

### Q16 - Revenue Rollup

- Hall detail rows: 12
- Venue subtotal rows: 6
- Grand total rows: 1
- Total result rows: 19
- Total sold tickets: 2610
- Gross ticket revenue: 2458050.00 TRY

Revenue is calculated from historical booking-line
ticket prices for confirmed and checked-in bookings.

### Q17 - Last-Minute Sales

The query returns twelve performance months.

A last-minute sale is defined as a booking confirmation
within seven days before the performance starts.

Examples:

- January: 717 of 795 tickets, 90.19 percent.
- February: 66 of 210 tickets, 31.43 percent.
- December: 21 of 45 tickets, 46.67 percent.

### Q18 - ABC Classification

Events are ranked by gross ticket revenue.

| Class | Events | Revenue share |
|---|---:|---:|
| A | 28 | 80.40% |
| B | 9 | 14.83% |
| C | 3 | 4.77% |
| Total | 40 | 100.00% |

The event crossing a classification threshold
is included in the class in which it starts.

Revenue ties are ordered by event ID.

### Q19 - Seat Availability History

The earliest scheduled performance is selected.

- Performance ID: 10
- Initial capacity: 240
- Blocked seats: 1
- Sold seats: 216
- Final available seats: 23
- History records: 673

Availability changes are calculated as follows:

- Initial AVAILABLE record: +1
- AVAILABLE to HELD: -1
- AVAILABLE to BLOCKED: -1
- HELD to SOLD: 0
- Transition back to AVAILABLE: +1

The running total uses changed_at and history_id
to ensure deterministic ordering.

### Q20 - Late Check-In Analysis

- Late ticket check-ins: 300
- Distinct customers: 56
- Distinct bookings: 100
- Average delay: 10 minutes

Window functions calculate each customer's
total late ticket check-ins and total late minutes.

The unit of analysis is an individual ticket check-in,
not a distinct customer visit.

## 5. Regression Testing

| Verification | Result |
|---|---|
| SQL queries 01-20 execution | PASS |
| Sample data volume checks | 17/17 PASS |
| Sample data consistency checks | 14/14 PASS |
| Q14 incomplete coverage test | PASS |
| Q14 complete coverage test | PASS |
| Q14 test transaction rollback | Completed |
| Final SQL execution exit code | 0 |

The final execution completed successfully
after the temporary Q14 test was rolled back.

## 6. Reproduction

Run against the database containing the updated seed:

    psql -U postgres -p 5433 -d ladin_tickets_m2_verify -v ON_ERROR_STOP=1 -f sql/10_queries.sql

Run sample data verification:

    psql -U postgres -p 5433 -d ladin_tickets_m2_verify -v ON_ERROR_STOP=1 -f sql/20_seed_data_tests.sql

Run the Q14 controlled verification:

    psql -U postgres -p 5433 -d ladin_tickets_m2_verify -v ON_ERROR_STOP=1 -f sql/20_query14_tests.sql

## 7. Limitations and Pending Review

The queries execute successfully against the current seed.

Observed row counts apply to this sample dataset
and may change when additional records are inserted.

The Q14 controlled test verifies the relational
division predicate using temporary assignments.

Interpretations of booking dates, monthly grouping,
ABC boundaries and late arrivals are documented above.

Final comparison with the exact Classroom scenario
catalog wording remains pending.

Database views and complete build integration
will be addressed in the following development sessions.