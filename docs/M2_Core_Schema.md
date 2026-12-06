# M2 - Core Database Schema Implementation

## Implementation Information

- Project: CMPE 351
- Scenario: S4 - Event Ticketing (Ladin Tickets)
- Date: 6 December 2026
- PostgreSQL: 17.12
- Database: ladin_tickets
- Schema: ticket

## Implemented Files

- sql/00_reset.sql
- sql/01_schema.sql
- sql/20_core_schema_tests.sql

## Implemented Tables

1. venue
2. hall
3. ticket_category
4. section
5. seat
6. organizer
7. event
8. concert
9. theatre_play
10. film_screening

## Database Verification

| Object | Count |
|---|---:|
| Schema | 1 |
| Tables | 10 |
| ENUM types | 4 |
| Primary keys | 10 |
| Foreign keys | 8 |
| UNIQUE constraints | 5 |
| CHECK entries including NOT NULL | 42 |

## Actual Constraint Test Results

| Test | Result |
|---|---|
| Valid records accepted | PASS |
| Primary key constraint | PASS |
| Foreign key constraint | PASS |
| Unique seat constraint | PASS |
| Check constraint | PASS |
| Not null constraint | PASS |
| ON DELETE RESTRICT | PASS |
| Commission rate constraint | PASS |

- Total tests: 8
- Successful tests: 8
- Failed tests: 0

Actual PostgreSQL output:

    NOTICE: SUCCESS: All core schema tests passed
    DO
    ROLLBACK

Test records were rolled back successfully.

## Implementation Decisions

- Identity columns generate surrogate primary keys.
- Natural candidate keys use UNIQUE constraints.
- Monetary values use exact NUMERIC data types.
- Commission rates range from 0 to 100 percent.
- ON DELETE RESTRICT protects referenced entities.
- ON DELETE CASCADE removes dependent event subtype records.
- ON UPDATE CASCADE preserves foreign key references.
- ENUM types restrict supported business states.

## Remaining Work

- Remaining 15 relational tables.
- Total and disjoint event specialization enforcement.
- Additional business rules.
- Sample data generation.
- SQL queries and views.
- Build script and integration tests.
- Functions, procedures, triggers and security.

## Conclusion

The core database schema was successfully implemented
and tested on PostgreSQL 17.12.

All eight constraint tests passed.
The original M1 submission remains unchanged.