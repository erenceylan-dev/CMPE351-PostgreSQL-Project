# Milestone 2 - SQL Queries 01-10

## Project Information

- Course: CMPE 351 - Database Systems
- Scenario: S4 - Event Ticketing
- Project: Ladin Tickets
- Date: 9 December 2026
- PostgreSQL: 17.12
- Verification database: ladin_tickets_m2_verify
- Schema: ticket
- Implementation: sql/10_queries.sql

## Objective

Implement and verify the first ten SQL queries
for the event ticketing scenario.

All queries execute inside a read-only transaction
without modifying the database records.

## Query Results

| Query | Description | Actual Result |
|---|---|---|
| Q01 | Event sales summary | 40 events, 120 performances |
| Q02 | Almost sold-out performances | 3 performances |
| Q03A | Customers without confirmed bookings | 20 customers |
| Q03B | Alternative NOT EXISTS implementation | Same 20 customers |
| Q04 | Monthly sales statistics | 12 months |
| Q05 | Top three events per city | 18 rows across 6 cities |
| Q06 | Above-average box-office clerks | 2 staff members |
| Q07 | Events without recent ticket sales | 20 events |
| Q08 | Incorrect booking totals | 0 inconsistent bookings |
| Q09 | December usher coverage | 3 section-level results |
| Q10 | Minimum versus premiere prices | 160 comparisons |

## SQL Techniques

- INNER JOIN and LEFT JOIN
- GROUP BY and HAVING
- Aggregate functions
- NOT EXISTS
- Common Table Expressions
- Window functions
- Conditional expressions
- Date and interval operations
- Read-only transactions

## Sample Data Improvements

The initial sample dataset produced no sold seats
for December performances.

Additionally, all premiere prices were equal
to the minimum prices of their respective events.

The seed script was improved by:

1. Redistributing 15 confirmed and 15 expired
   booking statuses.
2. Introducing a seasonal discount of 100 TRY
   for selected performances between May and August.

The original database was preserved.

A separate verification database was created using
the existing schema and updated seed script.

## Actual Verification Results

- Minimum record requirements: 17/17 PASS
- Data consistency checks: 14/14 PASS
- Total seed verification: 31/31 PASS
- SQL queries: 10/10 executed successfully
- SQL execution errors: 0

## Q09 - Usher Coverage

| Event | Sold Seats | Assigned Ushers | Coverage |
|---|---:|---:|---|
| Live Music Concert 39 | 9 | 1 | COVERED |
| Cinema Screening 29 | 18 | 0 | SHORTAGE |
| Theatre Production 19 | 18 | 0 | SHORTAGE |

Total December sold seats: 45.

The query demonstrates both covered sections
and missing usher assignments.

## Q10 - Price Comparison

The query returned 160 event-category comparisons.

- 80 comparisons with a price difference of 60 TRY
- 80 comparisons with a price difference of 0 TRY

Example:

- Event: Theatre Production 31
- Category: VIP
- Premiere price: 1010 TRY
- Minimum price: 950 TRY
- Difference: 60 TRY

## Monthly Sales Example

December 2026:

- Confirmed bookings by confirmation date: 8
- Net sales: 32544 TRY
- Average booking value: 4068 TRY

December performance ticket counts and December
confirmation counts use different date dimensions.

## Query Interpretation

Q03 includes historical confirmations.

Q04 calculates net sales as payments minus refunds.

Q07 uses the latest valid sale date in the dataset
as the reference point for its 90-day interval.

Q05 uses event ID as a deterministic tie-breaker.

Exact wording compliance with the original
assignment query specification remains to be reviewed.

## Reproduction

1. Create an empty verification database.
2. Create the ticket schema.
3. Execute sql/01_schema.sql.
4. Execute sql/06_seed.sql.
5. Execute sql/20_seed_data_tests.sql.
6. Execute sql/10_queries.sql.

The expected final output is:

    COMMIT
    SUCCESS: SQL Queries 01-10 executed.

## Conclusion

All ten implemented queries executed successfully.

The improved sample dataset provides more
representative query results while satisfying
all 31 existing sample data verification checks.