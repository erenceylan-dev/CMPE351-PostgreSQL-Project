# B4 — BCNF analysis of four implemented relations

Scenario: S4 — Event Ticketing. The line/detail relation named by the catalog is `booking_line`. The other selected relations are `seat`, `customer` and `price_list`. The analysis assumes the functional dependencies declared by the implemented keys and the catalog's business semantics, not accidental correlations in the sample data.

BCNF requires every determinant of a nontrivial functional dependency to be a superkey. A candidate key is a minimal superkey. Attribute closure is taken under the stated dependency set.

## 1. booking_line (required detail relation)

R = {booking_id, line_no, seat_id, ticket_price}.

Nontrivial generating FDs:

- (booking_id, line_no) → seat_id, ticket_price
- (booking_id, seat_id) → line_no, ticket_price

The first is the composite primary key; the second is the NOT NULL alternate UNIQUE key that prevents the same physical seat appearing twice in a booking. A booking can contain several seats and a seat can appear in bookings for different performances or at different historical times. Neither booking_id, line_no, seat_id nor ticket_price alone is a determinant of the remaining attributes. Ticket prices are historical (BR4); neither seat_id nor a category alone determines the stored price across bookings.

Closures: {booking_id,line_no}+ = R; {booking_id,seat_id}+ = R. Removing either attribute from either key leaves only the remaining singleton under the stated FDs. These are the two candidate keys. Both generating determinants are superkeys; their nontrivial consequences also have superkey determinants. Therefore the relation is in BCNF.

## 2. seat

R = {seat_id, section_id, row_label, seat_number}.

Generating FDs:

- seat_id → section_id, row_label, seat_number
- (section_id, row_label, seat_number) → seat_id

Closures: {seat_id}+ = R; {section_id,row_label,seat_number}+ = R. No proper subset of the natural location key identifies a seat: labels repeat between sections and seat numbers repeat between rows. The singleton surrogate key is trivially minimal. Both keys are declared (PK and NOT NULL UNIQUE). All nontrivial determinants are superkeys under these FDs, so the relation is in BCNF. Section/category or venue descriptions are stored in separate relations, not duplicated here.

## 3. customer

R = {customer_id, full_name, email, phone, city}.

Generating FDs:

- customer_id → full_name, email, phone, city
- email → customer_id, full_name, phone, city

Closures: {customer_id}+ = R; {email}+ = R. Each singleton key is minimal and declared, with email NOT NULL UNIQUE. Names, phone and city are not guaranteed unique; the optional phone is not a candidate key. All nontrivial determinants under the specified dependencies are superkeys. The relation is in BCNF.

## 4. price_list

R = {performance_id, category_id, price}.

Generating FD:

- (performance_id, category_id) → price

Closure: {performance_id,category_id}+ = R. The closures of the single attributes performance_id and category_id do not include price or the other key component. The composite PK is minimal. A performance can have several category prices, and a category price may differ between performances; category_id → price is explicitly not a business FD in the new schema. Price itself does not identify a performance or category. The sole nontrivial generating determinant is a superkey, hence the relation is in BCNF.

## Conclusion

All four relations satisfy BCNF with respect to the stated dependencies. The primary and alternate keys enforce the key-based FDs. Foreign keys provide referential integrity but are not by themselves proof of BCNF. The historical line price remains independent of later changes to the current price list.
