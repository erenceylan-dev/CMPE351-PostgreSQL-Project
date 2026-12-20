# Final - Index Optimization and Performance Analysis

## Environment

- PostgreSQL 17.12
- Scenario: S4 - Event Ticketing
- Date: 20 December 2026
- Dedicated database: ladin_tickets_perf_20261220

## Performance Data

| Measurement | Actual |
|---|---:|
| Original history records | 34680 |
| Additional history records | 300000 |
| Total history records | 334680 |

The generator selected 12500 eligible available seat keys
and created 24 transitions per key.

Each key received twelve complete AVAILABLE/BLOCKED cycles,
preserving its final AVAILABLE state.

Only the derived-state maintenance trigger was temporarily
disabled inside the dedicated benchmark transaction.
Foreign keys remained active. The trigger was enabled again
before validation and commit.

All generated transitions, latest seat statuses and
available-seat counters passed validation.

The performance generator is excluded from the normal build.

## Index Types

| Type | Example |
|---|---|
| Foreign-key index | idx_history_seat_id |
| Composite index | idx_history_performance_time |
| Partial index | idx_history_blocked |
| Expression index | idx_history_calendar_day |

Additional foreign-key indexes cover bookings, payments,
refunds and promotional redemptions.

## Actual Benchmark Results

ANALYZE was executed before both measurement sets.
All plans were collected with EXPLAIN (ANALYZE, BUFFERS).

| Query | Before (ms) | After (ms) | Before buffers | After buffers |
|---|---:|---:|---:|---:|
| P1 Running availability | 19.748 | 3.077 | 2511 | 105 |
| P2 Physical seat history | 21.189 | 0.220 | 2503 | 233 |
| P3 Recent blocked seats | 163.875 | 0.038 | 2503 | 5 |
| P4 Calendar day | 51.394 | 0.040 | 2503 | 5 |
| P5 Full aggregation | 32.765 | 30.184 | 2475 | 2475 |

Buffer counts represent top-level execution-plan shared
buffer hits plus reads, not unique physical disk pages.

## Execution Plan Analysis

### P1 - Composite index

The original Parallel Seq Scan changed to a Bitmap Index
Scan and Bitmap Heap Scan using idx_history_performance_time.

The sort remains because a bitmap scan does not guarantee
the index's ordering.

performance_id is first because the query applies an
equality filter on this attribute.

changed_at and history_id support chronological access
and deterministic ordering within a performance.

### P2 - Foreign-key index

The physical seat history query changed from a Parallel
Seq Scan to a Bitmap Index Scan using idx_history_seat_id.

The index restricts access to the requested physical seat
instead of scanning the entire history table.

### P3 - Partial index

PostgreSQL selected idx_history_blocked.

Only BLOCKED history records are indexed. The query's
predicate matches the partial-index condition.

The index ordering also supports the descending timestamp
and LIMIT 50 without a separate sort.

### P4 - Expression index

PostgreSQL selected idx_history_calendar_day.

The indexed expression changed_at::date matches the
expression used in the WHERE clause.

### P5 - Index not selected

The full aggregation retained a Parallel Seq Scan.

The query processes all history rows without a selective
predicate. Scanning the table directly is cheaper than
using the available indexes to retrieve most of the table.

## Evidence

- docs/evidence/EXPLAIN_Before_Indexes.txt
- docs/evidence/EXPLAIN_After_Indexes.txt

## Limitations

The measurements represent individual executions on
synthetic data in a local PostgreSQL environment.

Execution times vary with caching, operating-system
scheduling, hardware and concurrent activity.

The observed improvements are not guaranteed production
performance figures.

## Conclusion

The four required index types were implemented.

Four selective workloads benefited from index access.
The full-table aggregation correctly retained a
sequential scan.

The original submission tags remain unchanged.