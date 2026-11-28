# Requirements Document

**Project:** CMPE 351 – PostgreSQL Database Project  
**Scenario:** S4 — Event Ticketing (Ladin Tickets)  
**Database Schema:** `ticket`  
**Milestone:** M1  
**Version:** 1.0

## 1. Introduction

Ladin Tickets is an event ticketing company that sells tickets for concerts, theatre plays, and film screenings through online platforms and physical box offices.

The company operates in six cities: Istanbul, Ankara, Izmir, Bursa, Antalya, and Eskisehir.

The purpose of this project is to design and implement a PostgreSQL database that manages ticket reservations, seat availability, event performances, payments, refunds, promotional codes, staff assignments, and check-in operations while maintaining data integrity and security.

## 2. System Actors

| Actor | Main Responsibilities | Data Read | Data Modified |
|---|---|---|---|
| Box-office clerk | Create bookings, hold seats, confirm bookings and record ticket sales. | Customers, performances, seat availability, prices and promotions. | Bookings, booking lines and payments through authorized operations. |
| Door staff | Validate tickets and perform check-in operations. | Performances, bookings, tickets and seat information. | Check-in records and authorized booking statuses. |
| Event planner | Organize events, schedule performances and assign ushers. | Venues, halls, organizers, seats and staff. | Events, performances, price lists and usher assignments. |
| Finance officer | Monitor payments, refunds and organizer contracts. | Financial records, booking balances and contract terms. | Payments, refunds and financial contract information. |
| Marketing officer | Create and manage promotional campaigns. | Events, sales statistics and promo redemptions. | Promo codes and campaign definitions. |
| Administrator | Manage database access, configuration and system integrity. | All authorized system data. | System configuration, roles, permissions and administrative records. |

Customers are also represented in the system as business participants who purchase tickets online or through box offices.

## 3. Functional Requirements

| ID | Requirement |
|---|---|
| FR01 | The system shall manage venues, halls, sections and seats. |
| FR02 | The system shall support concerts, theatre plays and film screenings. |
| FR03 | The system shall allow an event to have multiple performances. |
| FR04 | The system shall maintain performance-specific ticket prices. |
| FR05 | The system shall maintain the current status of every seat for each performance. |
| FR06 | The system shall support online and box-office bookings. |
| FR07 | The system shall hold selected seats for a maximum of ten minutes before confirmation. |
| FR08 | The system shall prevent duplicate seat reservations and sales. |
| FR09 | The system shall validate promotional codes and their redemption limits. |
| FR10 | The system shall support multiple payments and partial refunds. |
| FR11 | The system shall calculate booking totals, discounts, service fees and VAT. |
| FR12 | The system shall allow each valid ticket to be checked in only once. |
| FR13 | The system shall support moving confirmed bookings between performances of the same event. |
| FR14 | The system shall manage staff, supervisors and usher assignments. |
| FR15 | The system shall maintain seat status history. |
| FR16 | The system shall audit changes to prices and organizer contract terms. |
| FR17 | The system shall restrict access to confidential financial information. |

## 4. Business Rules and Planned Enforcement

| Rule | Description | Planned Database Enforcement |
|---|---|---|
| BR1 | A seat has exactly one current status per performance. It cannot be held or sold twice. The number of remaining seats cannot be negative. | Composite primary key, CHECK constraints, row-level locking and seat status procedures. |
| BR2 | A booking can be confirmed only if it contains at least one line, the hold is no older than ten minutes, and every selected seat is currently HELD by that booking. Confirmation changes these seats to SOLD. | Confirmation procedure, transaction and row-level locking. |
| BR3 | Booking status follows HELD → CONFIRMED → CHECKED_IN. EXPIRED is allowed only from HELD. CANCELLED is allowed from HELD or CONFIRMED. Expiration and cancellation release seats. A ticket can be checked in only once and only for a CONFIRMED or CHECKED_IN booking. The first check-in changes the booking status to CHECKED_IN. | Status transition trigger, unique check-in constraint and authorized procedures. |
| BR4 | Each booking line stores the ticket price at booking time. Future price changes must not modify existing booking lines. | Stored price attribute, insertion trigger and restricted price updates. |
| BR5 | Promo codes can be redeemed only during their validity period and within their maximum redemption limit. Each booking uses at most one promo code. | UNIQUE constraints, validity checks and concurrency-safe redemption logic. |
| BR6 | Every seat status change is recorded in seat status history. The current status must match the latest history record, and seats_remaining must equal the number of AVAILABLE seats. | History trigger, controlled updates and consistency tests. |
| BR7 | Moving a confirmed booking requires new seats in the same ticket categories at another performance of the same event. All new seats become SOLD, all old seats become AVAILABLE, and line prices remain unchanged. The operation is atomic. | Move booking procedure, transaction and ordered row-level locking. |
| BR8 | A booking may receive multiple partial refunds. The total refunded amount cannot exceed the total paid amount. | Positive amount constraints, aggregate validation and booking-level locking. |
| BR9 | Booking total equals the sum of ticket prices minus the promotional discount plus a service fee of 10 TRY per ticket, followed by 20% VAT. Total payments cannot exceed the booking total. | Calculation function, triggers and payment validation. |
| BR10 | Referenced venues, halls, seats, events, customers and promo codes cannot be deleted. Deleting a performance without bookings deletes its price list, seat statuses and seat status history. | Foreign keys, ON DELETE RESTRICT and controlled cascading deletion. |
| BR11 | Changes to price-list prices and organizer contract terms must be recorded with old values, new values, the database user and timestamp. | Audit triggers and audit_log table with JSONB values. |
| BR12 | Only finance officers and administrators may access organizers' commission rates and contract fees. | Role-based privileges, column-level permissions and restricted views. |

## 5. Data Integrity Requirements

The database shall preserve the following integrity conditions:

- Every entity must have a primary key.
- Relationships must be represented through foreign keys.
- Every seat must belong to a valid section.
- Every performance must belong to a valid event and hall.
- Every booking must reference a valid customer and performance.
- Every booking line must reference a valid booking and seat.
- Selected seats must belong to the hall of the booking's performance.
- Monetary values must use exact numeric data types.
- Payment and refund amounts must be positive.
- Current seat availability must remain consistent with seat status history.
- Historical ticket prices must remain unchanged when current prices are updated.

## 6. Assumptions

The following assumptions are introduced for the initial database design:

1. All monetary values are stored in Turkish Lira (TRY).
2. Each event belongs to exactly one organizer.
3. Each performance takes place in exactly one hall.
4. Each section belongs to exactly one ticket category.
5. Each seat is identified within its section by its row and seat number.
6. Each booking is associated with exactly one performance at a time.
7. Online bookings do not require an associated box-office clerk.
8. Each event belongs to exactly one event type: concert, theatre play, or film screening.
9. Top-level staff members may have no supervisor.
10. A staff member working at the head office may have no venue assignment.
11. Each booking line represents exactly one ticket.
12. Promotional discounts are calculated from the ticket-price subtotal before service fees and VAT.
13. Expired bookings are processed through a controlled expiration operation.
14. Monetary totals are rounded to two decimal places.

## 7. Successful Operation Example

### Confirming a Booking

A customer selects two available seats for a concert performance.

The system performs the following operations:

1. Creates a booking with HELD status.
2. Verifies that both seats belong to the performance's hall.
3. Checks that both seats are AVAILABLE.
4. Holds both seats for the booking.
5. Creates two booking lines with their current ticket prices.
6. Records the seat status changes in the seat status history.
7. Verifies that the ten-minute hold period has not expired.
8. Confirms the booking and changes both seats to SOLD.
9. Updates the booking total and records any authorized payment.

Expected result:

- Booking status becomes CONFIRMED.
- Both seats become SOLD.
- The number of remaining seats is reduced by two compared with the initial state.
- Both booking lines retain their original ticket prices.
- Seat status history reflects all changes.
- No other booking can purchase the same seats.

## 8. Rejected Operation Example

### Attempting to Hold an Already Sold Seat

A second customer attempts to reserve a seat that is already SOLD for the same performance.

The system checks the current seat status and identifies that the requested seat is unavailable.

The operation is rejected with an appropriate error message.

Expected result:

- The existing booking remains unchanged.
- The original seat remains SOLD.
- No additional booking line is created by the rejected operation.
- No invalid seat status history record is inserted.
- The number of remaining seats remains unchanged.
- Any partial changes made by the rejected hold operation are rolled back.

## 9. Non-Functional Requirements

### Security

The database shall implement least-privilege access through PostgreSQL roles, privileges, restricted views and authorized procedures.

### Reliability

Business operations involving multiple records shall execute atomically. Failed operations shall not leave partially modified data.

### Consistency

Booking totals, payments, refunds, seat availability and status history shall remain consistent.

### Performance

Frequently accessed data shall be supported by appropriate indexes. Query performance shall be evaluated using PostgreSQL EXPLAIN ANALYZE during later milestones.

### Auditability

Financial changes and seat status transitions shall be traceable through audit records and status history.

### Reproducibility

The final database shall be reproducible from an empty PostgreSQL database using the documented build script.

### Maintainability

Database objects, SQL scripts, documentation and tests shall be organized in a GitHub repository with meaningful commit history.

## 10. Project Scope

Milestone 1 focuses on:

- Requirements analysis
- Business rule identification
- Initial ER model
- Legacy export normalization
- 3NF and BCNF analysis

Database implementation, sample data generation, query development, stored procedures, triggers, concurrency experiments and security tests will be completed during subsequent milestones.