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
