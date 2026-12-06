# B2 Verification — Positive and Negative Test Results

## 1. Test Environment

- Project: CMPE 351 — PostgreSQL Database Project
- Scenario: S4 — Event Ticketing (Ladin Tickets)
- Test Date: 6 December 2026
- PostgreSQL Version: 17.12
- Database: ladin_tickets
- Port: 5433

## 2. Objective

In response to the lecturer's feedback on Milestone 1,
a separate negative test case was implemented to verify
that the existing lossless join verification mechanism
detects intentional data inconsistencies.

The original positive verification script was preserved.

## 3. Test Files

| File | Purpose |
|---|---|
| sql/B2_Verification.sql | Original positive verification |
| sql/B2_Negative_Test.sql | Intentional inconsistency test |
| docs/B2_Test_Results.md | Actual test results |

## 4. Negative Test Implementation

After normalization and reconstruction, exactly one
value in the flattened source relation was modified.

```sql
UPDATE legacy_sales_1nf
SET paid_price = 451.00
WHERE order_no = 'O001'
  AND seat_code = 'PAR-C12';
```

| Attribute | Value |
|---|---|
| Order number | O001 |
| Seat code | PAR-C12 |
| Original paid price | 450.00 TRY |
| Modified paid price | 451.00 TRY |
| Reconstructed paid price | 450.00 TRY |
| Number of modified rows | 1 |

No normalized relation was modified.

This intentional change creates an inconsistency
between the flattened source relation and the
reconstructed relation.

## 5. Actual Negative Test Results

| Verification | Expected | Actual | Status |
|---|---:|---:|---|
| Original UNF rows | 6 | 6 | PASS |
| Flattened 1NF rows | 8 | 8 | PASS |
| Reconstructed rows | 8 | 8 | PASS |
| Modified source rows | 1 | 1 | PASS |
| Source minus reconstructed | 1 | 1 | PASS |
| Reconstructed minus source | 1 | 1 | PASS |
| Exception raised | Yes | Yes | PASS |

### Actual PostgreSQL Output

```text
UPDATE 1

Original UNF rows  | 6
Flattened 1NF rows | 8
Reconstructed rows | 8

(1 row)

(1 row)

psql:sql/B2_Negative_Test.sql:367: ERROR:  FAIL: Missing rows after reconstruction
CONTEXT:  PL/pgSQL function inline_code_block line 14 at RAISE
```

The verification mechanism raised the expected
exception after detecting the modified source value.

The negative test is therefore considered successful.

## 6. Transaction Recovery

The intentional exception caused the transaction
to enter an aborted state.

The following command was executed:

```sql
ROLLBACK;
```

Actual output:

```text
ROLLBACK
```

The failed transaction was successfully rolled back.

## 7. Positive Regression Test

After rolling back the negative test transaction,
the original positive verification script was
executed again.

```text
\i sql/B2_Verification.sql
```

### Actual Results

| Verification | Expected | Actual | Status |
|---|---:|---:|---|
| Original UNF rows | 6 | 6 | PASS |
| Flattened 1NF rows | 8 | 8 | PASS |
| Reconstructed rows | 8 | 8 | PASS |
| Missing rows | 0 | 0 | PASS |
| Extra rows | 0 | 0 | PASS |
| Lossless join verification | PASS | PASS | PASS |

### Actual PostgreSQL Output

```text
Original UNF rows  | 6
Flattened 1NF rows | 8
Reconstructed rows | 8

(0 rows)

(0 rows)

NOTICE: PASS: Decomposition is lossless for the sample data
```

The original positive verification mechanism
remains functional after the negative test.

## 8. Reproduction Instructions

Run the following commands from the repository root
using PostgreSQL 17.

### Positive Test

```bash
psql -U postgres -p 5433 -d ladin_tickets -v ON_ERROR_STOP=1 -f sql/B2_Verification.sql
```

Expected result:

```text
PASS: Decomposition is lossless for the sample data
```

### Negative Test

```bash
psql -U postgres -p 5433 -d ladin_tickets -v ON_ERROR_STOP=1 -f sql/B2_Negative_Test.sql
```

Expected result:

```text
ERROR: FAIL: Missing rows after reconstruction
```

The negative test intentionally terminates with
an error when ON_ERROR_STOP is enabled.

This is the expected behavior, not an unexpected
implementation failure.

## 9. Interpretation

Both the source and reconstructed relations contain
eight rows during the negative test.

However, the contents of one record are different.

This demonstrates that comparing row counts alone
is insufficient to establish lossless reconstruction.

The bidirectional EXCEPT ALL queries correctly
detected the inconsistency.

The verification mechanism raised the expected
exception instead of accepting incorrect data.

## 10. Final Test Summary

| Test | Expected Verification | Actual Verification | Test Result |
|---|---|---|---|
| Positive verification | PASS | PASS | SUCCESS |
| Negative verification | FAIL | FAIL | SUCCESS |
| Transaction recovery | ROLLBACK | ROLLBACK | SUCCESS |
| Positive regression test | PASS | PASS | SUCCESS |

All tests behaved as expected on PostgreSQL 17.12.

The lecturer's requested negative test has been
implemented and verified.

The original positive verification script and
the submitted m1 Git tag remain unchanged.