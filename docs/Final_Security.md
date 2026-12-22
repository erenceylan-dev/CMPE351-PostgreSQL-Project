# Final – Database security and BR12

## Design
The application schema uses seven NOLOGIN business roles. Two demo logins
(ticket_demo_clerk and ticket_demo_door) inherit their corresponding roles.
They have no password configured by the build; an administrator may set
passwords interactively using psql's `\password` if direct login is needed.
The test uses SET ROLE and SET SESSION AUTHORIZATION as the database superuser.
Role names exist cluster-wide, so use a dedicated development cluster.

| Role | Authorized access | Forbidden example |
|---|---|---|
| ticket_admin | Business data, controlled operations and financial administration | Direct seat ledger changes |
| box_office_clerk | Catalog, bookings, seat map and controlled booking/payment/promotion procedures | Direct balance changes, confidential organizer terms |
| door_staff | Venue-filtered ticket list and check-in procedure | Direct check-in writes, confidential terms |
| event_planner | Catalog and scheduling, prices and usher assignments | Direct booking changes, confidential terms |
| finance_officer | Organizer contracts, payment/refund insertion and balances | Direct seat ledger changes |
| marketing_officer | Sales summaries, promotions and campaign creation | Direct booking changes, confidential terms |
| auditor | Read-only relevant records and redacted audit view | Writes, raw audit log, confidential terms |

The technical ticket_routine_owner is separate from the seven business roles.
It has NOLOGIN and no members. Selected SECURITY DEFINER procedures and two
trigger functions use its restricted privileges, not the superuser's.
Their fixed search paths put pg_catalog first and pg_temp last.
PUBLIC receives no schema usage, table/sequence access or routine execution.
New routines must have their PUBLIC grants revoked in their installation
transaction; this script does not change database-wide default privileges.

Only ticket_admin and finance_officer receive direct SELECT access to the
organizer table. Others use v_organizer_directory, which excludes commission
and fee columns. The redacted audit view hides organizer before/after JSON
values, preventing the audit trail from circumventing BR12. Application roles
do not own business tables. A trusted operator remains responsible for DDL
and role administration.

Door identity comes from a protected login-to-staff mapping, not an
arbitrary custom GUC. A trusted superuser or ticket_admin may set a staff
context for administration; a normal mapped door login cannot spoof it.
The existing trigger verifies the employee belongs to the ticket's venue.
The clerk opening procedure also validates the mapped venue. Clerks have
role-level, not per-customer, access to the existing booking procedures.

The conceptual 25-entity ER is unchanged; staff_login_map is a technical
authentication mapping (login_name PK, staff_id UNIQUE FK -> staff).
Planner permissions allow editing existing schedules and assignments; creating
a full new performance's seat inventory remains an administrator operation.

## Verification
Execute sql/21_security_tests.sql on a freshly built development database
as postgres. The script attempts permitted and forbidden operations for
all seven roles, verifies redaction and performs actual clerk operations
and door check-in under simulated login identities. Forbidden SQL must report
42501. Fixtures roll back. The final integration runner saves actual logs.

Status: implementation prepared; execution evidence must be generated on
PostgreSQL before marking this work complete.
