# Part B2 — Normalizing the Legacy Export

**Project:** CMPE 351 — PostgreSQL Database Project  
**Scenario:** S4 — Event Ticketing (Ladin Tickets)  
**Milestone:** M1

## 1. Original Legacy Relation (UNF)

Before the implementation of the new ticketing system, box-office sales were stored in the following spreadsheet:

```text
legacy_sales(
    order_no,
    order_date,
    customer_email,
    customer_name,
    customer_city,
    performance_code,
    performance_start,
    event_code,
    event_title,
    organizer_name,
    hall_code,
    venue_city,
    seats,
    category_code,
    list_price,
    paid_price
)
```

The `seats` attribute may contain multiple seat codes in a single cell, such as:

```text
PAR-C12, PAR-C13, PAR-C14
```

Therefore, the original relation is not in First Normal Form.

## 2. First Normal Form (1NF)

### Violation

The `seats` attribute is non-atomic because it contains multiple values in a single field.

### Solution

Replace the multivalued attribute `seats` with an atomic attribute named `seat_code`.

Create one row for each seat in an order.

The resulting relation is:

```text
legacy_sales_1nf(
    order_no,
    order_date,
    customer_email,
    customer_name,
    customer_city,
    performance_code,
    performance_start,
    event_code,
    event_title,
    organizer_name,
    hall_code,
    venue_city,
    seat_code,
    category_code,
    list_price,
    paid_price
)
```

### Illustrative Example Before 1NF

| order_no | seats | category_code | list_price | paid_price |
|---|---|---|---:|---:|
| O001 | PAR-C12, PAR-C13 | CAT1 | 500 | 450 |

### Illustrative Example After 1NF

| order_no | seat_code | category_code | list_price | paid_price |
|---|---|---|---:|---:|
| O001 | PAR-C12 | CAT1 | 500 | 450 |
| O001 | PAR-C13 | CAT1 | 500 | 450 |

Every attribute now contains an atomic value.

Therefore, the resulting relation satisfies 1NF.

## 3. Functional Dependencies

The scenario specifies the following functional dependencies:

```text
FD1:
order_no → order_date, customer_email, performance_code

FD2:
customer_email → customer_name, customer_city

FD3:
performance_code → performance_start, event_code, hall_code

FD4:
event_code → event_title, organizer_name

FD5:
hall_code → venue_city

FD6:
category_code → list_price

FD7:
(order_no, seat_code) → category_code, paid_price
```

## 4. Candidate Key Analysis

The proposed candidate key is:

```text
K = {order_no, seat_code}
```

### 4.1 Attribute Closure

Initial closure:

```text
K+ = {order_no, seat_code}
```

Applying FD1:

```text
Add:
order_date, customer_email, performance_code
```

Applying FD2:

```text
Add:
customer_name, customer_city
```

Applying FD3:

```text
Add:
performance_start, event_code, hall_code
```

Applying FD4:

```text
Add:
event_title, organizer_name
```

Applying FD5:

```text
Add:
venue_city
```

Applying FD7:

```text
Add:
category_code, paid_price
```

Applying FD6:

```text
Add:
list_price
```

The final closure is:

```text
{order_no, seat_code}+ = {
    order_no,
    seat_code,
    order_date,
    customer_email,
    customer_name,
    customer_city,
    performance_code,
    performance_start,
    event_code,
    event_title,
    organizer_name,
    hall_code,
    venue_city,
    category_code,
    list_price,
    paid_price
}
```

The closure contains every attribute of the relation. Therefore, the proposed key is a superkey.

### 4.2 Minimality

The closure of `order_no` is:

```text
{order_no}+ = {
    order_no,
    order_date,
    customer_email,
    customer_name,
    customer_city,
    performance_code,
    performance_start,
    event_code,
    event_title,
    organizer_name,
    hall_code,
    venue_city
}
```

It does not determine `seat_code`, `category_code`, `paid_price` or `list_price`.

The closure of `seat_code` is:

```text
{seat_code}+ = {seat_code}
```

It does not determine the remaining attributes.

Neither attribute can be removed from the proposed key.

Therefore, `{order_no, seat_code}` is minimal.

### 4.3 Candidate Key Uniqueness

Neither `order_no` nor `seat_code` appears on the right-hand side of any given functional dependency.

Consequently, every candidate key must contain both attributes.

Since their combination determines all attributes and is minimal, the only candidate key is:

```text
(order_no, seat_code)
```

The combination `(performance_code, seat_code)` is not a candidate key because the legacy system retains cancelled orders, allowing the same seat of the same performance to appear in multiple orders.

## 5. Second Normal Form (2NF)

### Violation

The relation has a composite candidate key:

```text
(order_no, seat_code)
```

However, several non-prime attributes depend only on `order_no`, which is a proper subset of the candidate key.

The dependency causing the partial dependency violation is:

```text
order_no → order_date, customer_email, performance_code
```

Additional attributes are determined transitively through `order_no`.

### Decomposition

The relation is decomposed into:

```text
Order_2NF(
    order_no PK,
    order_date,
    customer_email,
    customer_name,
    customer_city,
    performance_code,
    performance_start,
    event_code,
    event_title,
    organizer_name,
    hall_code,
    venue_city
)
```

```text
Order_Seat_2NF(
    order_no PK, FK,
    seat_code PK,
    category_code,
    list_price,
    paid_price
)
```

### Explanation

Order-level attributes are separated from seat-level attributes.

In `Order_Seat_2NF`, the non-key attributes depend on the complete composite key rather than on only one component.

The partial dependencies have been removed.

Both relations satisfy 2NF, although transitive dependencies remain.

## 6. Third Normal Form (3NF)

### Violations

The following transitive dependencies remain in `Order_2NF`:

```text
order_no → customer_email
customer_email → customer_name, customer_city
```

```text
order_no → performance_code
performance_code → performance_start, event_code, hall_code
```

```text
performance_code → event_code
event_code → event_title, organizer_name
```

```text
performance_code → hall_code
hall_code → venue_city
```

In `Order_Seat_2NF`, the following transitive dependency remains:

```text
(order_no, seat_code) → category_code
category_code → list_price
```

### Decomposition

The resulting relations are:

#### Legacy_Order

```text
Legacy_Order(
    order_no PK,
    order_date,
    customer_email FK,
    performance_code FK
)
```

#### Legacy_Customer

```text
Legacy_Customer(
    customer_email PK,
    customer_name,
    customer_city
)
```

#### Legacy_Performance

```text
Legacy_Performance(
    performance_code PK,
    performance_start,
    event_code FK,
    hall_code FK
)
```

#### Legacy_Event

```text
Legacy_Event(
    event_code PK,
    event_title,
    organizer_name
)
```

#### Legacy_Hall

```text
Legacy_Hall(
    hall_code PK,
    venue_city
)
```

#### Legacy_Category

```text
Legacy_Category(
    category_code PK,
    list_price
)
```

#### Legacy_Order_Seat

```text
Legacy_Order_Seat(
    order_no PK, FK,
    seat_code PK,
    category_code FK,
    paid_price
)
```

All non-prime attributes now depend on candidate keys, and the transitive dependencies have been removed.

Therefore, the resulting relations satisfy 3NF.

## 7. Boyce-Codd Normal Form (BCNF)

A relation satisfies BCNF when every determinant of every non-trivial functional dependency is a superkey.

| Relation | Determinant | Candidate Key | BCNF |
|---|---|---|---|
| Legacy_Order | order_no | order_no | Yes |
| Legacy_Customer | customer_email | customer_email | Yes |
| Legacy_Performance | performance_code | performance_code | Yes |
| Legacy_Event | event_code | event_code | Yes |
| Legacy_Hall | hall_code | hall_code | Yes |
| Legacy_Category | category_code | category_code | Yes |
| Legacy_Order_Seat | order_no, seat_code | order_no, seat_code | Yes |

Under the supplied functional dependencies, every non-trivial determinant in each resulting relation is a superkey.

Therefore, all seven relations satisfy BCNF.

No further decomposition is necessary.

## 8. Lossless Join Decomposition

A binary decomposition is lossless if the common attributes functionally determine all attributes of at least one of the resulting relations.

The decomposition steps satisfy this condition:

| Decomposition | Common Attribute | Determined Relation |
|---|---|---|
| Order_2NF and Order_Seat_2NF | order_no | Order_2NF |
| Customer extraction | customer_email | Legacy_Customer |
| Performance extraction | performance_code | Performance relation before further decomposition |
| Event extraction | event_code | Legacy_Event |
| Hall extraction | hall_code | Legacy_Hall |
| Category extraction | category_code | Legacy_Category |

Every decomposition step is lossless under the supplied functional dependencies.

The original flattened relation can be reconstructed through natural matching of the primary and foreign keys.

The reconstruction path is:

```text
Legacy_Order_Seat
    JOIN Legacy_Order
    JOIN Legacy_Customer
    JOIN Legacy_Performance
    JOIN Legacy_Event
    JOIN Legacy_Hall
    JOIN Legacy_Category
```

The decomposition does not lose information or introduce spurious tuples.

The SQL verification script will compare the flattened 1NF sample and the reconstructed relation in both directions using `EXCEPT ALL`.

Both comparisons are expected to return zero rows.

## 9. Dependency Preservation

The decomposition preserves every original functional dependency.

| Dependency | Relation |
|---|---|
| FD1 | Legacy_Order |
| FD2 | Legacy_Customer |
| FD3 | Legacy_Performance |
| FD4 | Legacy_Event |
| FD5 | Legacy_Hall |
| FD6 | Legacy_Category |
| FD7 | Legacy_Order_Seat |

Each original functional dependency can be enforced within a single resulting relation.

No join is required to enforce the original dependencies.

Therefore, the decomposition is dependency-preserving.

## 10. Extra Question: List Price and Paid Price

In the legacy system, each ticket category had one fixed list price for the whole season.

Therefore, the following dependency held:

```text
category_code → list_price
```

In the new ticketing system, prices are defined individually for each performance and ticket category.

The new functional dependency is:

```text
(performance_id, category_id) → price
```

A ticket category may have different prices for different performances. Consequently, the category alone no longer determines the ticket price.

The historical ticket price must remain stored in every booking line because current price-list values may change after a booking is created.

This satisfies BR4, which requires the original booking-time ticket price to be preserved.

Promotional codes may also reduce the amount paid. BR5 requires promo redemptions to respect their validity periods and redemption limits.

Therefore, historical ticket charges and promotional discounts must be preserved rather than recalculated using current prices or current promotion settings.

In the new design, the booking line stores the historical ticket price, while the booking's promotional redemption records the applied discount.

The legacy `paid_price` attribute represents historical sales information and must not be replaced by a lookup of the current list price.

## 11. Final Result

The original unnormalized legacy export has been transformed into seven BCNF relations.

The decomposition is:

- In First Normal Form.
- In Second Normal Form.
- In Third Normal Form.
- In Boyce-Codd Normal Form.
- Lossless under the supplied functional dependencies.
- Dependency-preserving.

The accompanying SQL verification script will demonstrate the reconstruction using sample data and bidirectional `EXCEPT ALL` comparisons.

## 12. Actual SQL Verification Results

The verification script was successfully executed
on PostgreSQL 18.4.

| Verification | Actual Result |
|---|---:|
| Original UNF rows | 6 |
| Flattened 1NF rows | 8 |
| Reconstructed rows | 8 |
| Missing rows (EXCEPT ALL) | 0 |
| Extra rows (EXCEPT ALL) | 0 |

Automated verification result:

PASS: Decomposition is lossless for the sample data.

All seven normalized relations were successfully
created and populated.

The verification transaction was rolled back
successfully after completing the tests.

The verification script was successfully tested on
PostgreSQL 18.4 and PostgreSQL 17.12.

All verification tests passed on both versions.
PostgreSQL 17.12 is the target database version.