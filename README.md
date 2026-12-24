Scenario: S4 — Event Ticketing

# Ladin Tickets — PostgreSQL Database Project

## Project Information

- Course: CMPE 351 — Database Systems
- Semester: Fall 2026
- Scenario: S4 — Event Ticketing
- Company: Ladin Tickets
- Database Schema: ticket
- Project Type: Individual

## Project Overview

Ladin Tickets is an event ticketing system designed to manage
concerts, theatre plays, film screenings, venues, halls, seats,
performances, bookings, payments, refunds, promotional codes,
staff assignments and ticket check-in operations.

The project focuses on relational database design,
normalization, data integrity, transaction management,
query optimization and database security.

## Milestone 1 — Database Design

Milestone 1 includes requirements analysis, business rules,
an initial ER diagram and normalization exercises.

### Deliverables

| Deliverable | File |
|---|---|
| Requirements Document | [REQUIREMENTS.md](docs/REQUIREMENTS.md) |
| ER Diagram | [ER.pdf](docs/ER.pdf) |
| Editable ER Diagram | [ER.drawio](docs/ER.drawio) |
| Part B2 — Normalization | [B2_Normalization.md](docs/B2_Normalization.md) |
| Part B3 — Normalization | [B3_Normalization.md](docs/B3_Normalization.md) |
| B2 SQL Verification | [B2_Verification.sql](sql/B2_Verification.sql) |

## ER Model

The initial ER model contains 25 entity types and includes:

- Primary and foreign keys
- Cardinality and participation constraints
- Weak entities
- Many-to-many relationships with attributes
- Recursive staff-supervisor relationship
- Total and disjoint event specialization

## Normalization

### Part B2

The legacy sales export is normalized from UNF to BCNF.

- Candidate key analysis
- Attribute closures
- Partial dependencies
- Transitive dependencies
- Lossless join decomposition
- Dependency preservation
- Bidirectional EXCEPT ALL verification

### Part B3

The usher assignment relation is analyzed as a
3NF-but-not-BCNF case.

The BCNF decomposition is lossless but is not fully
dependency-preserving.

## SQL Verification Results

The B2 verification script was successfully executed
using PostgreSQL 18.4.

| Test | Result |
|---|---:|
| Original UNF rows | 6 |
| Flattened 1NF rows | 8 |
| Reconstructed rows | 8 |
| Missing rows | 0 |
| Extra rows | 0 |
| Lossless join verification | PASS |

The verification script was successfully tested on both
PostgreSQL 18.4 and PostgreSQL 17.12.
PostgreSQL 17.12 is the target version for this project.

## Running the B2 Verification

Create a local database:

    createdb -U postgres -p 5433 ladin_tickets

Run the verification script from the repository root:

    psql -U postgres -p 5433 -d ladin_tickets -v ON_ERROR_STOP=1 -f sql/B2_Verification.sql

Both EXCEPT ALL queries should return zero rows.

The verification transaction is rolled back after execution.

## Technologies

- PostgreSQL
- SQL
- Git and GitHub
- Visual Studio Code
- Draw.io
- Mermaid
- Markdown

## Milestones

| Milestone | Deadline | Git Tag |
|---|---|---|
| M1 | 29 November 2026 | m1 |
| M2 | 13 December 2026 | m2 |
| Final | 27 December 2026 | v1.0 |

## Project Status

- [x] Scenario selection
- [x] Requirements analysis
- [x] Business rules
- [x] ER diagram V1
- [x] B2 normalization
- [x] B2 SQL verification
- [x] B3 normalization
- [x] Database schema implementation
- [x] Sample data generation
- [x] SQL queries and views
- [ ] Functions and procedures
- [ ] Triggers
- [ ] Index optimization
- [ ] Concurrency experiments
- [ ] Database security
- [ ] Final report and demonstration

## AI Assistance

ChatGPT was used to assist with requirements documentation,
ER modeling, normalization analysis and SQL script preparation.

<!-- BEGIN M2 BUILD GUIDE -->
## Milestone 2 — Working database

PostgreSQL 17 (target 17.12), schema `ticket`. The M2 build creates the schema, five required views and realistic sample data. It does not load the separate performance dataset or claim that Final procedures, triggers, security and concurrency requirements are finished.

### Setup and build (Linux/macOS/Git Bash)

Use a dedicated empty database; the build runs the project reset script and recreates the `ticket` schema. Do not run against a database containing project data you need to keep.

```bash
export PGHOST=localhost PGPORT=5433 PGUSER=postgres
createdb ladin_tickets_m2
bash build.sh ladin_tickets_m2
psql -X -d ladin_tickets_m2 -v ON_ERROR_STOP=1 -P pager=off -f sql/10_queries.sql
psql -X -d ladin_tickets_m2 -v ON_ERROR_STOP=1 -f sql/20_seed_data_tests.sql -f sql/20_view_tests.sql -f sql/20_query09_tests.sql -f sql/20_query14_tests.sql
```

Adjust port/user to your local server (5433 is this project's Windows PostgreSQL 17 installation). `build.sh` accepts an explicit dedicated database name and stops on any SQL error. Set `PSQL` to the full psql executable path if it is not on PATH. Passwords are entered locally; do not commit them.

### Windows PowerShell reproducible integration verification

With PostgreSQL 17 running and Git for Windows installed, from the repository root:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\verify_m2.ps1
```

The script creates uniquely named new local verification databases, runs schema-only tests separately from the seeded build (so fixture sequence changes do not affect seed IDs), invokes the actual Bash build, measures its duration, verifies all 22 query outputs against the expected row-count comments, executes controlled positive/negative tests, and opens all five views. The databases are retained for inspection. It does not modify the `m1` tag, push commits or submit coursework.

### Documentation and evidence

- [B1 mapping](docs/B1_Relational_Mapping.md)
- [B4 BCNF](docs/B4_BCNF_Analysis.md)
- [SQL specification review](docs/M2_SQL_Specification_Review.md)
- [Q14 exact-key verification](docs/M2_Q14_Exact_Key_Tests.md)
- [View design and tests](docs/M2_Database_Views.md)
- [Fresh-build integration results](docs/M2_Integration_Test_Results.md), produced on a successful verification run

Full role enforcement, transactional routines and triggers, additional performance data, index evidence, concurrency experiments, security tests, report and video are Final-stage deliverables. AI assistance was used for SQL/view test design, documentation and build automation; actual execution evidence is produced locally and reviewed by the student.
<!-- END M2 BUILD GUIDE -->

## Final milestone — implementation and verification

- [Required SQL functions](docs/Final_SQL_Functions.md)
- [Stored procedures, triggers and business rules](docs/Final_Business_Rules.md)
- [Index optimization](docs/Final_Performance_Analysis.md)
- [Concurrency analysis](docs/Final_Concurrency_Analysis.md)
- [Security and role matrix](docs/Final_Security.md)
- [Promotion concurrency evidence](docs/evidence/promo_feedback/Final_Verification.txt)

Use a dedicated PostgreSQL 17 development database. The build resets the
ticket schema, not the entire database. Security installation requires a
trusted build administrator with role creation privileges. The build does
not store any demo password. With standard libpq environment variables
configured, run `bash build.sh <new_database>` after creating the database.

On Windows, run `powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\verify_final.ps1`
from the repository root. It creates a separate database, prompts once for
the password and writes actual build/regression/security logs to
`docs/evidence/final/`. No repository commit, tag or push is performed.


## Final Deliverables and Verification

| Deliverable | File |
|---|---|
| Final Report | [REPORT.pdf](docs/REPORT.pdf) |
| ER Diagram | [ER.pdf](docs/ER.pdf) |
| Editable ER Diagram | [ER.drawio](docs/ER.drawio) |
| Security Documentation | [Final_Security.md](docs/Final_Security.md) |
| Integration Test Evidence | [summary.txt](docs/evidence/final/summary.txt) |
| Demo Plan | [Final_Demo_Plan.md](docs/Final_Demo_Plan.md) |

### Final Verification Results

- PostgreSQL 17.12
- 25 business tables and one technical login-mapping table
- 20 required SQL queries and five required views
- 185 successful checks, including repeated seed validation
- 32 successful security checks
- 10 successful concurrency experiments
- Clean database build: 1.2 seconds
- Zero failed integration test suites

The conceptual ER diagram is preserved. The technical authentication
mapping is explained in the final report.
