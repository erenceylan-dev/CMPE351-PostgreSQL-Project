# M2 - Q14 Exact-Key Verification

## Overview

- Date: 12 December 2026
- Scenario: S4 - Event Ticketing
- Instructor feedback: Issue #10
- Database: PostgreSQL 17.12
- Test script: sql/20_query14_tests.sql

## Objective

Verify query results by comparing exact key sets,
rather than relying only on result row counts.

## Test Design

The selected demonstration hall is hall_id 1.
It contains four sections.

Two existing ushers were selected:

- Usher A: staff_id 9
- Usher B: staff_id 10

Temporary assignment changes were used to create
different section coverage scenarios.

## Actual Test Results

| Test | Expected | Actual | Result |
|---|---|---|---|
| Negative baseline | Empty set | Empty set | PASS |
| Positive case A | (9, 1) | (9, 1) | PASS |
| Equal cardinality | 1 row in both cases | 1 row in both cases | PASS |
| Missing key | (9, 1) | (9, 1) | PASS |
| Unexpected key | (10, 1) | (10, 1) | PASS |
| Wrong-key rejection | Rejected | Rejected | PASS |
| Positive case B | (10, 1) | (10, 1) | PASS |
| Both ushers incomplete | Empty set | Empty set | PASS |

## Exact-Key Comparison

The expected and actual key sets are compared
using EXCEPT ALL in both directions.

This detects missing keys, unexpected keys
and duplicate result rows.

The equal-cardinality mismatch produced:

    difference | staff_id | hall_id
    MISSING    | 9        | 1
    UNEXPECTED | 10       | 1

Both cases returned one row, but their keys differed.

The exact-key assertion correctly rejected
the incorrect expected result.

## Execution Result

All Q14 assertions passed.

Temporary changes were rolled back.

PostgreSQL exit code: 0.

## Conclusion

The extended tests demonstrate that matching
row counts alone cannot establish query correctness.

The expected key set is now verified independently.

The test query was extracted from sql/10_queries.sql
when the test script was generated.
## Additional Lecturer Feedback - 13 December 2026

### Partial Coverage Despite Sufficient Assignment Count

A controlled fixture was created for hall 1 and staff 10.

| Measurement | Actual result |
|---|---:|
| Required sections | 4 |
| Assignment count | 4 |
| Distinct covered sections | 3 |
| Missing section ID | 4 |

Despite having four assignments, staff 10 was correctly
excluded from the Q14 result because one required
section was missing.

Expected and actual result keys matched exactly.

### Cross-Hall Coverage Test

The unfiltered distinct section count reached 5,
exceeding the 4 required sections.

However, only 3 sections of the target hall were covered.
Assignments in another hall did not compensate for the
missing target-hall section.

### Actual PostgreSQL Output

PASS: Assignment count is sufficient but one required section is missing

PASS: Partial coverage excluded despite sufficient assignment count - exact key set verified (1 rows)

PASS: Unfiltered distinct section count (5) reaches required count (4)

PASS: Other-hall sections cannot replace missing target-hall sections - exact key set verified (1 rows)

ROLLBACK

Exit code: 0

All previous Q14 regression tests also passed.
The original query did not require modification.


## December 17, 2026 - Repeated Composite-Key Regression Tests

Following the latest lecturer feedback, additional tests
were implemented in sql/20_query14_tests.sql.

### Q14 Repeated Performance Identifiers

Two ushers were assigned to the same performances.

Expected and actual complete coverage keys:

| staff_id | hall_id |
|---:|---:|
| 9 | 1 |
| 10 | 1 |

Both exact result keys were verified.

After removing one required section from the second
usher's coverage, the incomplete usher was correctly excluded.

### Repeated Local Seat Numbers

The same local seat code A1 exists in two sections:

| seat_id | section_id | Local seat |
|---:|---:|---|
| 1 | 1 | A1 |
| 61 | 2 | A1 |

Q14 returns staff and hall identifiers.
Seat-status composite keys were therefore verified independently
without changing the original Q14 query.

Expected and actual seat-status composite keys:

| performance_id | seat_id |
|---:|---:|
| 1 | 1 |
| 1 | 61 |
| 2 | 1 |
| 2 | 61 |

Both result sets contained the same four composite keys.

### Equal-Cardinality Negative Test

One expected key was deliberately replaced.

| Difference | performance_id | seat_id |
|---|---:|---:|
| MISSING | 3 | 1 |
| UNEXPECTED | 1 | 1 |

Although both result sets contained four rows,
the incorrect composite-key set was rejected.

Bidirectional EXCEPT ALL comparisons verified exact
result identity rather than row counts alone.

### Actual PostgreSQL Results

    PASS: Both ushers share the same performance identifiers
    PASS: Repeated performances - both complete ushers
    PASS: Repeated performances - incomplete usher excluded
    PASS: Same local seat code exists in two distinct sections
    PASS: Repeated performance and seat identifiers
    PASS: Equal row counts but incorrect composite keys rejected
    PASS: Restored complete composite key set
    ROLLBACK
    SUCCESS: All Q14 exact-key and equal-cardinality tests passed.
    Exit code: 0

All original and additional tests passed on PostgreSQL 17.

The test transaction was rolled back successfully.

The original M1 and M2 submission tags are preserved.
