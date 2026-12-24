# Final - Concurrency Experiments

## Environment

- PostgreSQL 17.12
- Scenario: S4 - Event Ticketing
- Dedicated database: ladin_tickets_concurrency_20261220
- Performance ID: 1
- Test seat IDs: 1 and 2
- Independent PostgreSQL sessions: A and B

Each experiment uses a controlled starting state.
Session scripts are stored under concurrency/.
Actual execution evidence is stored under
docs/evidence/concurrency/.

## Actual Results

| Experiment | Expected | Actual | SQLSTATE | Result |
|---|---:|---:|---|---|
| Lost update | 9 | 9 | - | PASS |
| Row locking | 8 | 8 | - | PASS |
| Atomic update | 8 | 8 | - | PASS |
| Repeatable read | 9 | 9 | 40001 | PASS |
| Deadlock | 10 | 10 | 40P01 | PASS |
| Ordered locks | 10 | 10 | - | PASS |
| Write skew RC | 2 | 2 | - | PASS |
| Write skew RR | 2 | 2 | - | PASS |
| Write skew Serializable | 1 | 1 | 40001 | PASS |
| Guarded promotion | 1 | 1 | 23514 | PASS |

Total experiments: 10
Passed: 10
Failed: 0

## Experiment 1 - Lost Update

Initial available-seat counter: 10.

| Session A | Session B |
|---|---|
| Begins READ COMMITTED | Begins READ COMMITTED |
| Reads counter = 10 | Reads counter = 10 |
| Writes 10 - 1 | Retains stale value |
| Commits counter = 9 | Writes 10 - 1 |
| - | Commits counter = 9 |

Actual result: 9 instead of 8.

Both transactions calculate their updates from the same
previously read value. One logical decrement is lost.

### Solution 1 - Row locking

| Session A | Session B |
|---|---|
| SELECT FOR UPDATE | Requests the same row lock |
| Reads 10 | Waits |
| Updates counter to 9 | Waits |
| Commits | Obtains lock and reads 9 |
| - | Updates to 8 and commits |

Actual result: 8.

### Solution 2 - Atomic conditional update

| Session A | Session B |
|---|---|
| Executes atomic decrement | Requests atomic decrement |
| Updates counter to 9 | Waits |
| Commits | Updates current value to 8 |
| - | Commits |

The update uses seats_remaining = seats_remaining - 1
with a seats_remaining > 0 condition.

Actual result: 8.

## Experiment 2 - Repeatable Read

| Session A | Session B |
|---|---|
| Begins REPEATABLE READ | Begins REPEATABLE READ |
| Reads 10 | Reads 10 |
| Updates counter to 9 | Retains original snapshot |
| Commits | Attempts conflicting update |
| - | Receives SQLSTATE 40001 |
| - | Rolls back |

PostgreSQL rejects the conflicting update rather than
silently overwriting the committed change.

Actual counter: 9.

The rejected operation must be retried in a new
transaction if the business operation is still required.

## Experiment 3 - Deadlock

| Session A | Session B |
|---|---|
| Locks seat 1 | Locks seat 2 |
| Requests seat 2 | Requests seat 1 |
| Participates in circular wait | Participates in circular wait |

PostgreSQL detects the deadlock and aborts one transaction
with SQLSTATE 40P01. The remaining transaction can proceed.

The exact victim is recorded in the session evidence.

### Solution - Consistent lock ordering

| Session A | Session B |
|---|---|
| Locks seat 1 | Requests seat 1 |
| Locks seat 2 | Waits |
| Commits | Obtains seat 1 |
| - | Locks seat 2 and commits |

Both sessions acquire locks in the same order.

No deadlock occurs.

## Experiment 4 - Promotion Write Skew

The promotion has one remaining redemption.

### READ COMMITTED

| Session A | Session B |
|---|---|
| Reads one remaining use | Reads one remaining use |
| Creates redemption | Creates a different redemption |
| Commits | Commits |

Actual result: two redemptions for a one-use promotion.

### REPEATABLE READ

Both transactions retain their initial snapshots.

They insert distinct redemption records, so a direct
same-row write conflict does not prevent the anomaly.

Actual result: two redemptions.

### SERIALIZABLE

| Session A | Session B |
|---|---|
| Reads remaining quota | Reads remaining quota |
| Attempts redemption | Attempts redemption |
| Serializable dependency detected | Serializable dependency detected |

PostgreSQL aborts one transaction with SQLSTATE 40001.

Actual result: exactly one committed redemption.

### Production promotion guard

The existing promotion trigger serializes competing
redemption attempts by updating the parent promotion row.

One transaction succeeds. The competing transaction
is rejected with SQLSTATE 23514 because the remaining
quota has been exhausted.

Actual result: exactly one committed redemption.

## ACID Analysis

- Atomicity: aborted transactions do not persist their
  individual database changes.
- Consistency: conditional updates, row locking and
  promotion enforcement protect business invariants.
- Isolation: concurrency anomalies depend on the
  transaction isolation level and locking strategy.
- Durability: successful transactions remain committed
  and are observable in an independent session.

Crash recovery was not tested separately.

## Experimental Controls and Limitations

The counter experiments deliberately simulate concurrent
counter writes without creating complete seat bookings.

The promotion guard is temporarily disabled only in the
dedicated concurrency database for anomaly demonstrations.

The guard is enabled again in the protected experiment
and after the test runner completes.

Session overlap is coordinated using controlled delays.
Exact waiting durations and deadlock victims may vary.

A statement executed after a transaction failure may
receive SQLSTATE 25P02 until the transaction ends.

The experiments demonstrate specific concurrency
scenarios rather than proving all possible interleavings safe.

## Conclusion

All ten concurrency experiments passed.

Lost update, deadlock and write skew were reproduced
and appropriate mitigation strategies were demonstrated.

Both M1 and M2 submission tags remain unchanged.

## Lecturer Feedback - Issue #19

### Concurrent Last-Redemption Atomicity Test

Executed: 22 December 2026.

Two independent READ COMMITTED transactions attempted
to consume the final available use of the same promotion.

Unlike the earlier experiment, each transaction created
its own booking and held a seat inside the transaction
before attempting the promotion redemption.

Both sessions observed one remaining promotion use.

| Session A | Session B |
|---|---|
| Creates booking and holds seat | Creates booking and holds a different seat |
| Observes one remaining use | Observes one remaining use |
| Inserts redemption | Waits for Session A's promotion lock |
| Commits successfully | Receives SQLSTATE 23514 |
| Booking persists | Transaction rolls back completely |

Actual lock contention was confirmed using
pg_stat_activity and pg_blocking_pids().

Session B waited approximately 19.71 seconds.

### Actual Results

| Verification | Actual |
|---|---:|
| Initial promotion redemptions | 0 |
| Final promotion redemptions | 1 |
| Remaining promotion quota | 0 |
| Accepted bookings | 1 |
| Rejected bookings persisted | 0 |
| Rejected booking lines persisted | 0 |
| Rejected seat statuses persisted | 0 |
| Rejected history records persisted | 0 |

The rejected seat remained available and its history
remained unchanged. Available-seat counters remained
consistent.

The rejected transaction received SQLSTATE 23514
from constraint promo_redemption_limit.

All verification assertions passed.

### Reproduction Scripts

- concurrency/05_promo_feedback_setup.sql
- concurrency/05_promo_feedback_A.sql
- concurrency/05_promo_feedback_B.sql
- concurrency/05_promo_feedback_verify.sql

### Actual Evidence

- docs/evidence/promo_feedback/Initial_State.txt
- docs/evidence/promo_feedback/Session_A.txt
- docs/evidence/promo_feedback/Session_B.txt
- docs/evidence/promo_feedback/Session_B_Errors.txt
- docs/evidence/promo_feedback/Lock_Evidence.txt
- docs/evidence/promo_feedback/Final_Verification.txt

The experiment was performed in a dedicated test database
without disabling the promotion guard.

This additional experiment addresses lecturer feedback
by demonstrating concurrent quota enforcement and complete
rollback of the rejected reservation.


## Lecturer Feedback - Reproducible Promotion Verification

Date: 24 December 2026

The concurrent last-promotion experiment was executed twice
using independently rebuilt PostgreSQL databases.

| Verification | Run 1 | Run 2 |
|---|---:|---:|
| Initial usage | 0 | 0 |
| Initial remaining quota | 1 | 1 |
| Successful bookings | 1 | 1 |
| Usage increase | 1 | 1 |
| Final remaining quota | 0 | 0 |
| Rejected bookings | 0 | 0 |

Both runs used the identical initial fixture fingerprint:

    0|1|1|0|1:1:4,2:19:1

The final SQL assertion verifies that successful bookings
and promotion usage increase are both equal to one.

Both tests passed, including actual lock contention,
SQLSTATE 23514 rejection and complete rollback verification.

### Reproduction

    powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\verify_promo_repeat.ps1

### Evidence

- docs/evidence/promo_repeat/
- concurrency/05_promo_feedback_setup.sql
- concurrency/05_promo_feedback_verify.sql

Result: PASS - Both repeated experiments completed successfully.
