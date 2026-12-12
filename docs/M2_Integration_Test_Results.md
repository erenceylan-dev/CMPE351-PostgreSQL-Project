# M2 - Fresh-build integration test results

Executed locally: 2026-12-12 18:10:58 +03:00
PostgreSQL server: 17.12
Fresh database: ladin_tickets_m2_20261212_180912
Separate schema-test database: ladin_m2_schema_20261212_180912
Actual Bash build duration: 1.741 seconds (limit < 120).

## Execution evidence

| Stage | Observed result | Status |
|---|---|---|
| 00_server_version | Exit 0 | PASS |
| 01_create_schema_test_db | Exit 0 | PASS |
| 02_create_fresh_build_db | Exit 0 | PASS |
| 03_core_schema | Exit 0 | PASS |
| 03_seat_uniqueness | Exit 0 | PASS |
| 03_relational_schema | Exit 0 | PASS |
| 04_fresh_bash_build | Exit 0 | PASS |
| Fresh build timing | 1.741 seconds, limit < 120 | PASS |
| 05_b2_negative | Expected SQL failure, exit 3 | PASS |
| 06_b2_positive | Exit 0 | PASS |
| 07_specialization_negative | Expected SQL failure, exit 3 | PASS |
| 08_seed_after_negative | Exit 0 | PASS |
| 09_q09 | Exit 0 | PASS |
| 10_q14 | Exit 0 | PASS |
| 11_views | Exit 0 | PASS |
| 12_seed_after_rollbacks | Exit 0 | PASS |
| 13_all_queries | Exit 0 | PASS |
| 14_query_content | Exit 0 | PASS |
| 15_catalog_and_open_views | Exit 0 | PASS |

Seed checks before and after controlled tests: 31/31 and 31/31.
View assertions: 10/10.
Two intentional negative scripts were required to return their specific SQL errors; all other commands returned exit code 0.

## Query result count verification

| Query | Source comment | Actual | Status |
|---|---:|---:|---|
| Q01 | 40 | 40 | PASS |
| Q02 | 3 | 3 | PASS |
| Q03A | 20 | 20 | PASS |
| Q03B | 20 | 20 | PASS |
| Q04 | 12 | 12 | PASS |
| Q05 | 18 | 18 | PASS |
| Q06 | 2 | 2 | PASS |
| Q07 | 20 | 20 | PASS |
| Q08 | 0 | 0 | PASS |
| Q09 | 0 | 0 | PASS |
| Q10 | 160 | 160 | PASS |
| Q11 | 30 | 30 | PASS |
| Q12 | 10 | 10 | PASS |
| Q13 | 12 | 12 | PASS |
| Q14 | 0 | 0 | PASS |
| Q15A | 2 | 2 | PASS |
| Q15B | 6 | 6 | PASS |
| Q16 | 19 | 19 | PASS |
| Q17 | 12 | 12 | PASS |
| Q18 | 40 | 40 | PASS |
| Q19 | 673 | 673 | PASS |
| Q20 | 300 | 300 | PASS |

## Five view counts (time-dependent open-booking count)

```text
 v_seat_availability   |       120
 v_open_bookings       |        24
 v_monthly_sales       |        12
 v_booking_balance     |       960
 v_organizer_directory |        10
```

## Reproduction and scope

See README.md and docs/evidence/m2/ for actual captured console logs. The query-content assertions are executed against temporary views generated from the current query file; the views test includes exact-key, threshold, financial fan-out and WITH CHECK OPTION cases. Temporary fixture changes were rolled back, and the repeated seed checks passed. The 300,000-row performance dataset and Final-stage routines, triggers, permissions and concurrency tests are excluded from this M2 build.

