# B1 — ER-to-relational mapping

Scenario: S4 — Event Ticketing (Ladin Tickets). Schema: `ticket`.

The M1 ER diagram was used as the starting point. The 25 entity/relation names, attributes and key annotations in the archived M1 Draw.io diagram were compared with the M2 schema supplied on December 9. The mapping below documents the implemented relational design, rather than redefining the catalog's legacy B2/B3 examples. PostgreSQL enum types implement the diagram's conceptual status/type attributes. The M1 tag is preserved.

## Relations and keys

`PK` identifies the primary key, `UQ` an alternate unique key, and `FK` a reference to the indicated relation. All listed foreign keys are declared in `sql/01_schema.sql`.

| Relation | PK | FKs (target) | Alternate unique key / purpose |
|---|---|---|---|
| venue | venue_id | — | (name, city, address) |
| hall | hall_id | venue_id → venue | (venue_id, name) |
| ticket_category | category_id | — | category_code |
| section | section_id | hall_id → hall; category_id → ticket_category | (hall_id, name) |
| seat | seat_id | section_id → section | (section_id, row_label, seat_number) |
| organizer | organizer_id | — | contract terms confidential |
| event | event_id | organizer_id → organizer | event_type discriminator |
| concert | event_id | event_id → event | subtype |
| theatre_play | event_id | event_id → event | subtype |
| film_screening | event_id | event_id → event | subtype |
| performance | performance_id | event_id → event; hall_id → hall | (hall_id, start_time) |
| price_list | (performance_id, category_id) | performance_id → performance; category_id → ticket_category | price on the relationship |
| customer | customer_id | — | email |
| staff | staff_id | venue_id → venue; supervisor_id → staff | optional venue and supervisor |
| booking | booking_id | customer_id → customer; performance_id → performance; staff_id → staff | optional staff for online bookings |
| booking_line | (booking_id, line_no) | booking_id → booking; seat_id → seat | (booking_id, seat_id) |
| promo_code | promo_code_id | — | code |
| promo_redemption | booking_id | booking_id → booking; promo_code_id → promo_code | one redemption per booking |
| payment | payment_id | booking_id → booking | multiple payments per booking |
| refund | refund_id | booking_id → booking | multiple refunds per booking |
| check_in | (booking_id, line_no) | (booking_id, line_no) → booking_line; staff_id → staff | at most one check-in per line |
| seat_status | (performance_id, seat_id) | performance_id → performance; seat_id → seat; booking_id → booking | one current status for a seat at a given performance |
| seat_status_history | history_id | performance_id → performance; seat_id → seat; booking_id → booking | multiple changes for the same pair |
| usher_assignment | (staff_id, performance_id) | staff_id → staff; performance_id → performance; section_id → section | section on the relationship |
| audit_log | audit_id | — | table_name and record_key identify the audited subject across tables |

## Mapping decisions

**Weak entities.** A booking line has no independent business identifier: the owner's booking_id plus its partial key line_no identify it. Its composite PK also allows check_in to reference exactly one line. A physical seat is identified within its section by row_label and seat_number. A surrogate seat_id simplifies references, but the natural weak-entity key is still mandatory and unique. Availability is scoped by performance_id, seat_id, not just by a textual seat label; the same seat can be sold for different performances.

**Many-to-many with attributes.** Performance and ticket_category map to price_list, with the price depending on both keys. Staff and performance map to usher_assignment; its section_id describes the assigned section. Booking-to-seat is represented by booking_line with line number and historical ticket price. Performance-to-seat is represented by seat_status and history. The current state pair is unique while the history permits multiple changes. Promo code-to-booking is promo_redemption, with redemption time and discount; booking_id as PK enforces at most one promo per booking. The legacy B3 functional dependency that an usher always works in the same section is an exercise assumption, not a new restriction imposed on this operational design.

**Recursive relationship.** staff.supervisor_id is a nullable FK to staff.staff_id. It models zero or one direct supervisor per employee and zero or many reports. A CHECK prohibits self-supervision. It does not detect longer supervisor cycles; that restriction is not specified by the catalog.

**Specialization.** event is the supertype. The three subtype tables reuse event_id as both PK and FK. This avoids irrelevant nullable subtype attributes and prevents duplicate rows in each subtype. Total/disjoint and discriminator consistency are checked by the seed verification and controlled negative test. The PK/FK design alone does not enforce cross-table total/disjoint membership. Full write-time enforcement remains a Final-stage concern; no claim is made that M2 constraints alone enforce all business rules.

## Cardinality and participation

A mandatory many-to-one reference is a NOT NULL FK on the dependent relation; the referenced row can have many dependents. Nullable references represent optional participation, such as a head-office staff member, top-level supervisor, online booking without a clerk and an available seat with no booking. Subtypes and check-in use shared keys to implement at most one corresponding dependent row. Minimum counts, hall consistency and cross-table business rules are validated in the sample-data tests where not enforceable with simple FK/CHECK constraints.

## Referential actions

All declared FKs use ON UPDATE CASCADE to preserve references if a key changes. ON DELETE RESTRICT is used for ordinary dependent records (including booking history, seat references and financial records) to prevent deleting referenced business data. Event subtype rows cascade when their event is deleted. Performance price lists, current seat states, seat-state history and usher assignments cascade with an unreferenced performance, as required by BR10; bookings restrict performance deletion. Staff supervisor deletion sets supervisor_id to NULL rather than deleting employees. Other relationships remain restricted. The full rule and privileges implementation is scheduled for the Final milestone.

## Evidence

- `docs/ER.drawio` / `docs/ER.pdf` (M1 diagram)
- `sql/01_schema.sql` (actual relational declarations)
- `sql/20_core_schema_tests.sql`, `sql/20_seat_uniqueness_tests.sql`, `sql/20_relational_schema_tests.sql`
- `sql/20_seed_data_tests.sql`, `sql/20_specialization_negative_test.sql`
