# M2 — SQL specification review

Reference: original S4 catalog, 28 November 2026. Review completed against the 20 numbered questions. The observed counts below are from the December 10 local PostgreSQL verification; a fresh-build comparison is performed by `scripts/verify_m2.ps1` and recorded in `docs/M2_Integration_Test_Results.md` when it succeeds.

| Query | Catalog requirement / implementation | Previously observed rows |
|---|---|---:|
| Q01 | Event performance count, sold tickets and ticket revenue | 40 |
| Q02 | Performances below 10% remaining capacity | 3 |
| Q03A | No confirmed booking, LEFT JOIN IS NULL | 20 |
| Q03B | No confirmed booking, NOT EXISTS | 20 |
| Q04 | Monthly net sales, confirmed bookings and average booking value | 12 |
| Q05 | Top three events per city by tickets sold | 18 |
| Q06 | Above-average box-office clerk sales, HAVING with subquery | 2 |
| Q07 | Events without recent sales, last 90 days of the data | 20 |
| Q08 | Stored versus recomputed booking totals | 0 |
| Q09 | December performance-level numerical usher shortage | 0 |
| Q10 | Minimum and premiere price by event/category | 160 |
| Q11 | Staff, supervisor and venue headcount | 30 |
| Q12 | Promo usage over 80% | 10 |
| Q13 | Booking lead days per event type and quarter | 12 |
| Q14 | Ushers covering all sections of selected hall, double NOT EXISTS | 0 |
| Q15A | Customer cities without venue, EXCEPT | 2 |
| Q15B | Cities in both sets, INTERSECT | 6 |
| Q16 | Hall/venue ticket revenue and total, ROLLUP | 19 |
| Q17 | Tickets sold within last seven days before performance | 12 |
| Q18 | ABC classification, cumulative ticket revenue | 40 |
| Q19 | Seat history and running availability | 673 |
| Q20 | Late ticket check-ins and customer late-arrival count | 300 |

## Decisions and evidence

- Q03 treats a historically confirmed booking (including a later cancellation with confirmation timestamp) as confirmed history; both forms return the same customer keys.
- Q04 defines monthly net receipts as payments minus refunds, with separate aggregates and confirmation-date booking counts.
- Q06 includes clerks with zero sales in the average. Q07 uses the latest valid sale as the data cutoff.
- Q08 must return zero inconsistent booking totals; this does not replace rule-enforcement tests.
- Q09 counts distinct sold sections and distinct usher-assigned sections per performance; it is a numerical shortage comparison rather than a section-by-section audit. Controlled tests cover both a shortage and a non-shortage.
- Q13 uses held_at as the booking timestamp. Q14 uses hall_id 1 as the selected hall and verifies exact result keys in both directions; issue #10 was addressed in commit 75022a3.
- Q16 uses historical ticket-line prices, excluding cancelled bookings. Q17 groups by performance month. Q18 puts the threshold-crossing event in the class in which its cumulative share starts. Q19 uses the earliest performance and starts from zero before initial status history. Q20 counts late ticket check-ins, not unique customer visits.
- The result-count comparison alone is not proof of semantic correctness. `sql/20_query09_tests.sql`, `sql/20_query14_tests.sql` and the fresh-build content assertions provide additional evidence. All 22 result sets are checked against the source comments during the integration run.
