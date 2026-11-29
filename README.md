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
- [ ] Database schema implementation
- [ ] Sample data generation
- [ ] SQL queries and views
- [ ] Functions and procedures
- [ ] Triggers
- [ ] Index optimization
- [ ] Concurrency experiments
- [ ] Database security
- [ ] Final report and demonstration

## AI Assistance

ChatGPT was used to assist with requirements documentation,
ER modeling, normalization analysis and SQL script preparation.