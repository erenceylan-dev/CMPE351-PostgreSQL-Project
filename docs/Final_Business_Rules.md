# Final - Stored Procedures, Triggers and Business Rules

## Implementation Information

- Project: CMPE 351 - PostgreSQL Database Systems
- Scenario: S4 - Event Ticketing
- Planned tasks: December 18-19, 2026
- Implementation and verification date: December 19, 2026
- PostgreSQL: 17.12

## Required Stored Procedures

| Procedure | Purpose | Result |
|---|---|---|
| ticket.hold_seats | Hold available seats and create booking lines | PASS |
| ticket.confirm_booking | Confirm a valid hold and sell its seats | PASS |
| ticket.check_in_ticket | Check in an eligible ticket | PASS |
| ticket.move_booking | Move a confirmed booking to another performance | PASS |

## Required Trigger Mechanisms

| Mechanism | Purpose | Result |
|---|---|---|
| Seat history trigger | Synchronize current seat status and available seat count | PASS |
| Booking status trigger | Enforce valid lifecycle transitions | PASS |
| Booking line triggers | Fill initial prices and calculate booking totals | PASS |
| Audit triggers | Record price and organizer contract changes | PASS |

Additional triggers enforce promotion redemption limits,
check-in eligibility, payment limits and refund limits.

## Business Rule Verification

| Rule | Verified behavior | Result |
|---|---|---|
| BR1 | Unique performance-seat identity | PASS |
| BR2 | Empty and expired holds rejected; valid confirmation succeeds | PASS |
| BR3 | Status transitions, cancellation, expiration and check-in | PASS |
| BR4 | Original stored ticket prices preserved | PASS |
| BR5 | Promotion validity and usage limits | PASS |
| BR6 | Current seat state, history and available seat counters | PASS |
| BR7 | Atomic booking movement with original prices preserved | PASS |
| BR8 | Excessive refund rejected | PASS |
| BR9 | Automatic booking totals and overpayment rejection | PASS |
| BR10 | Referenced performance protected; unused performance cascades | PASS |
| BR11 | Price and contract change audit records | PASS |
| BR12 | Confidential-data access and authorization | Pending security stage |

The PASS results refer to the specific scenarios executed,
not exhaustive enforcement of every possible direct SQL operation.

## Atomicity Experiments

### Experiment 1 - Partial Seat Hold

The first requested seat was held successfully within the
operation. A subsequent invalid seat caused the procedure
to fail.

Verified rollback of:

- Booking lines.
- Current seat states.
- Seat history records.
- Available-seat counter.
- Booking total.

Result: PASS.

### Experiment 2 - Partial Booking Move

A temporary test trigger injected a failure during the
target seat sale, after the original booking had been
partially moved.

Verified rollback of:

- Booking performance reference.
- Booking line seat references.
- Original ticket prices.
- Original sold-seat states.
- Target available-seat states.
- Both performance counters.
- Seat history records.

Result: PASS.

The test-only trigger and transactional test records were
removed by the final ROLLBACK.

## Lecturer Feedback - Promotion Redemptions

The latest lecturer feedback was addressed by testing a
second redemption after the final available use.

- Error SQLSTATE: 23514
- Constraint: promo_redemption_limit
- Remaining quota before rejection: 0
- Remaining quota after rejection: 0
- Partial booking records: None
- Original successful redemption: Preserved

## Clean Database Verification

Verification database:

    ladin_tickets_final_20261219_235000

The schema, functions, views, seed data, triggers and
procedures were installed on an empty database with psql
ON_ERROR_STOP enabled.

The SQL files were executed in build script order.

| Test suite | Passed | Failed |
|---|---:|---:|
| Procedure, atomicity and business rule assertions | 30 | 0 |
| Function and promotion assertions | 21 | 0 |
| Seed data assertions | 31 | 0 |
| Total | 82 | 0 |

Actual results:

    SUCCESS: Procedure, atomicity and business rule tests passed.
    SUCCESS: All required SQL function tests passed.
    SUCCESS: All sample data tests passed.
    Exit code: 0

The Q14 regression suite also passed separately.

## Design Decisions

- Seat history drives current seat-state changes.
- Performance rows are locked during seat operations.
- Procedures do not commit internally.
- Promotion usage is calculated from redemption records.
- Booking-line seat uniqueness is deferrable to support
  valid seat replacements during a booking move.
- Door staff context currently uses a session setting.
- Audit records retain previous and new JSONB values.
- Triggers are installed after the existing synthetic seed data.

## Remaining Work

- Index optimization and performance experiments.
- Concurrent transaction experiments.
- Roles, authenticated staff context and BR12 security.
- Review of direct table-write permissions.
- Final integrated verification.
- Final report and demonstration video.

The original m1 and m2 submission tags remain unchanged.