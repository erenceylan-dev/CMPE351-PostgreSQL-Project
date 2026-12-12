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