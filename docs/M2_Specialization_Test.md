# Event Specialization Negative Test

## Test Environment

- Project: CMPE 351 - PostgreSQL Database Project
- Scenario: S4 - Event Ticketing (Ladin Tickets)
- Date: 9 December 2026
- PostgreSQL Version: 17.12
- Database: ladin_tickets
- Schema: ticket

## Objective

Address the lecturer's feedback by demonstrating that
the existing sample data verification detects a missing
event subtype while minimum record requirements remain
satisfied.

## Test Implementation

A separate negative test was implemented in:

sql/20_specialization_negative_test.sql

The test temporarily removes one concert subtype
record without deleting its parent event.

The operation is performed inside a transaction.

The original verification script is executed using
the psql relative include command:

    \ir 20_seed_data_tests.sql

The original positive verification script remains
unchanged.

## Actual Negative Test Results

| Verification | Result |
|---|---|
| Minimum record checks | 17/17 PASS |
| Other consistency checks | 13/13 PASS |
| Event specialization | Expected FAIL |
| Negative test | SUCCESS |

Actual PostgreSQL output:

    ERROR: FAIL: Invalid event specialization
    CONTEXT: PL/pgSQL function inline_code_block line 284 at RAISE

The verification mechanism successfully detected
the missing event subtype.

All minimum volume requirements remained satisfied.

## Transaction Recovery

The negative test terminates with ON_ERROR_STOP enabled.

The uncommitted transaction is rolled back when the
psql connection closes.

No permanent subtype deletion is committed.

## Positive Regression Test

The original sample data verification script was
executed again after the negative test.

Actual results:

- Minimum record checks: 17/17 PASS
- Data consistency checks: 14/14 PASS
- Total verification checks: 31/31 PASS

Actual PostgreSQL output:

    NOTICE: PASS: Total and disjoint event data
    NOTICE: SUCCESS: All sample data tests passed
    DO

## Interpretation

Minimum record counts alone are insufficient to
guarantee correct event specialization.

Every event must have exactly one corresponding
subtype record matching its declared event type.

The existing verification detects a violation
even when minimum data volumes remain valid.

## Reproduction

Run sql/20_specialization_negative_test.sql with
ON_ERROR_STOP enabled.

The expected result is:

    ERROR: FAIL: Invalid event specialization

Then execute sql/20_seed_data_tests.sql again.

All 31 positive verification checks should pass.

## Limitations

This test verifies the existing data validation
mechanism. Automatic enforcement through database
triggers remains a subsequent implementation task.

## Conclusion

The negative test detected the expected inconsistency.

The positive regression test passed all 31 checks.

The original M1 submission remains unchanged.