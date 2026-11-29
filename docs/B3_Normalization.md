# Part B3 — A 3NF-but-not-BCNF Case

**Project:** CMPE 351 — PostgreSQL Database Project  
**Scenario:** S4 — Event Ticketing (Ladin Tickets)  
**Milestone:** M1

## 1. Original Relation

The scenario provides the following relation:

```text
usher_assignment(
    performance_code,
    section_code,
    usher_id
)
```

The following business conditions apply:

- For a given performance and section, there is exactly one usher.
- Each usher always works in the same section.

For simplicity, the following abbreviations are used:

| Symbol | Attribute |
|---|---|
| P | performance_code |
| S | section_code |
| U | usher_id |

Therefore, the original relation can be represented as:

```text
R(P, S, U)
```

## 2. Functional Dependencies

Based on the given business conditions, the following
functional dependencies hold:

```text
FD1: (P, S) → U

FD2: U → S
```

FD1 means that a specific performance and section
combination determines exactly one usher.

FD2 means that each usher always works in the same
section.

## 3. Candidate Key Analysis

### 3.1 First Candidate Key

Consider the following attribute set:

```text
K1 = {P, S}
```

Attribute closure:

```text
{P, S}+ = {P, S, U}
```

By applying FD1, the usher is determined.

Since the closure contains every attribute of the
relation, {P, S} is a superkey.

To prove minimality:

```text
{P}+ = {P}

{S}+ = {S}
```

Neither attribute individually determines the
complete relation.

Therefore, neither attribute can be removed.

The first candidate key is:

```text
K1 = (performance_code, section_code)
```

### 3.2 Second Candidate Key

Consider the following attribute set:

```text
K2 = {P, U}
```

Attribute closure:

```text
{P, U}+ = {P, U, S}
```

By applying FD2, the usher determines the section.

Since the closure contains every attribute of the
relation, {P, U} is a superkey.

To prove minimality:

```text
{P}+ = {P}

{U}+ = {U, S}
```

Neither individual attribute determines the
complete relation.

Therefore, neither attribute can be removed.

The second candidate key is:

```text
K2 = (performance_code, usher_id)
```

### 3.3 All Candidate Keys

| Candidate Key | Attribute Closure | Minimal |
|---|---|---|
| {P, S} | {P, S, U} | Yes |
| {P, U} | {P, S, U} | Yes |

The attribute P does not appear on the right-hand
side of any supplied functional dependency.

Consequently, every candidate key must contain P.

P alone is insufficient to determine all attributes.
Adding either S or U produces a minimal superkey.

Therefore, the only candidate keys are:

```text
(performance_code, section_code)

(performance_code, usher_id)
```

### 3.4 Prime Attributes

A prime attribute is an attribute that belongs to
at least one candidate key.

| Attribute | Prime Attribute |
|---|---|
| performance_code | Yes |
| section_code | Yes |
| usher_id | Yes |

All three attributes are prime attributes.

There are no non-prime attributes in the relation.

## 4. Third Normal Form (3NF)

A relation satisfies Third Normal Form if, for every
non-trivial functional dependency X → A, at least one
of the following conditions holds:

1. X is a superkey.
2. A is a prime attribute.

### 4.1 Evaluation of FD1

```text
(P, S) → U
```

The determinant (P, S) is a candidate key.

Therefore, FD1 satisfies Third Normal Form.

### 4.2 Evaluation of FD2

```text
U → S
```

The attribute closure of U is:

```text
{U}+ = {U, S}
```

U is not a superkey because it does not determine P.

However, S is a prime attribute because it belongs
to the candidate key (P, S).

Therefore, FD2 also satisfies Third Normal Form.

### 4.3 Conclusion

| Dependency | Determinant Is Superkey | RHS Is Prime | 3NF |
|---|---|---|---|
| (P, S) → U | Yes | Yes | Satisfied |
| U → S | No | Yes | Satisfied |

Every attribute in the original relation is prime.
Consequently, every non-trivial functional dependency
with a single attribute on its right-hand side satisfies
the prime-attribute condition of 3NF.

Therefore, the original relation is in Third Normal Form.

## 5. Boyce-Codd Normal Form (BCNF)

A relation satisfies Boyce-Codd Normal Form if the
determinant of every non-trivial functional dependency
is a superkey.

### 5.1 Evaluation of Functional Dependencies

| Dependency | Determinant | Superkey | BCNF |
|---|---|---|---|
| (P, S) → U | (P, S) | Yes | Satisfied |
| U → S | U | No | Violated |

The following functional dependency violates BCNF:

```text
U → S
```

The determinant U is not a superkey because:

```text
{U}+ = {U, S}
```

Its closure does not contain P.

Unlike 3NF, BCNF does not allow an exception
based on the right-hand-side attribute being prime.

Therefore:

```text
The original relation is in 3NF but not in BCNF.
```

## 6. BCNF Decomposition

The dependency causing the BCNF violation is:

```text
usher_id → section_code
```

To remove this violation, the original relation
is decomposed into two relations.

### 6.1 Relation 1 — Usher_Section

```text
Usher_Section(
    usher_id PK,
    section_code
)
```

Primary key:

```text
usher_id
```

Functional dependency:

```text
usher_id → section_code
```

The determinant is the primary key.

Therefore, Usher_Section satisfies BCNF.

### 6.2 Relation 2 — Performance_Usher

```text
Performance_Usher(
    performance_code PK,
    usher_id PK, FK
)
```

Composite primary key:

```text
(performance_code, usher_id)
```

Foreign key:

```text
usher_id → Usher_Section(usher_id)
```

Under the supplied functional dependencies, the
projected relation contains no non-trivial functional
dependency with a determinant that is not a superkey.

Therefore, Performance_Usher satisfies BCNF.

### 6.3 Decomposition Summary

| Relation | Attributes | Primary Key | Normal Form |
|---|---|---|---|
| Usher_Section | U, S | U | BCNF |
| Performance_Usher | P, U | P, U | BCNF |

Both resulting relations satisfy Boyce-Codd
Normal Form.

## 7. Lossless Join

The original relation is:

```text
R(P, S, U)
```

The decomposed relations are:

```text
R1(U, S)

R2(P, U)
```

Their common attribute is:

```text
R1 ∩ R2 = {U}
```

According to FD2:

```text
U → S
```

Therefore:

```text
U → {U, S}
```

A binary decomposition is lossless if the common
attributes functionally determine all attributes
of at least one of the resulting relations.

In this case, the common attribute U determines
every attribute of R1.

Therefore, the lossless join condition is satisfied.

The original relation can be reconstructed by
joining Usher_Section and Performance_Usher
using usher_id.

```sql
SELECT
    pu.performance_code,
    us.section_code,
    pu.usher_id
FROM Performance_Usher AS pu
JOIN Usher_Section AS us
    ON pu.usher_id = us.usher_id;
```

For any valid instance of the original relation,
the decomposition and subsequent join preserve
the original tuples without introducing spurious
tuples.

Therefore, the decomposition is lossless.

## 8. Dependency Preservation

The original functional dependencies are:

```text
FD1: (P, S) → U

FD2: U → S
```

After decomposition, the following results are obtained:

| Functional Dependency | Preserved Locally | Relation |
|---|---|---|
| U → S | Yes | Usher_Section |
| (P, S) → U | No | Requires cross-table enforcement |

The functional dependency U → S is preserved
within Usher_Section and can be enforced using
its primary key.

However, the dependency (P, S) → U cannot be
enforced directly within a single resulting relation.

This is because P and S are stored in separate
relations.

Under the projected functional dependencies:

```text
{P, S}+ = {P, S}
```

The closure does not contain U.

Therefore, the original dependency (P, S) → U
cannot be derived from the projected functional
dependencies alone.

Consequently, the BCNF decomposition is lossless
but not dependency-preserving.

## 9. Example of the Non-Preserved Dependency

Consider the following example records.

### 9.1 Usher_Section

| usher_id | section_code |
|---|---|
| U001 | SEC-A |
| U002 | SEC-A |

### 9.2 Performance_Usher

| performance_code | usher_id |
|---|---|
| P001 | U001 |
| P001 | U002 |

Both relations independently satisfy their
primary key constraints.

However, joining the relations produces the
following result:

| performance_code | section_code | usher_id |
|---|---|---|
| P001 | SEC-A | U001 |
| P001 | SEC-A | U002 |

The same performance and section combination
determines two different ushers.

This violates the original functional dependency:

```text
(performance_code, section_code) → usher_id
```

The example demonstrates that enforcing the
primary keys and foreign key of the decomposed
relations is insufficient to preserve every
original functional dependency.

This does not contradict the lossless join proof.
Lossless decomposition reconstructs valid original
relations correctly, whereas dependency preservation
concerns whether independently modified decomposed
relations can violate the original dependencies.

## 10. Enforcing the Non-Preserved Dependency

The missing functional dependency can be enforced
using a PostgreSQL trigger or a controlled assignment
procedure.

Before inserting or updating a performance
assignment, the database should perform the
following operations:

1. Find the section associated with the usher.
2. Check existing assignments for the same performance
   and section.
3. Determine whether another usher is already assigned
   to that combination.
4. Reject the operation if a conflicting assignment
   exists.
5. Apply an appropriate transaction isolation and
   locking strategy to prevent concurrent conflicts.

Updates to Usher_Section must also be validated,
because changing an usher's section could create
conflicts in existing performance assignments.

For example, SERIALIZABLE transactions with
appropriate retry handling can prevent conflicting
concurrent changes, provided all relevant writes
follow the same validation rules.

The trigger or procedure must enforce the uniqueness
component of the following dependency:

```text
(performance_code, section_code) → usher_id
```

A separate completeness validation is necessary
if every required performance-section combination
must have exactly one usher.

This enforcement mechanism is a proposed solution.
Its implementation is outside the scope of the
B3 normalization exercise in Milestone 1.

## 11. Final Conclusion

The original relation has two candidate keys:

```text
(performance_code, section_code)

(performance_code, usher_id)
```

It satisfies 3NF because the right-hand side
of the BCNF-violating functional dependency
is a prime attribute.

It does not satisfy BCNF because usher_id
is not a superkey.

The resulting BCNF relations are:

```text
Usher_Section(usher_id, section_code)

Performance_Usher(performance_code, usher_id)
```

### Final Results

| Criterion | Result |
|---|---|
| Original relation in 1NF | Yes |
| Original relation in 2NF | Yes |
| Original relation in 3NF | Yes |
| Original relation in BCNF | No |
| Number of candidate keys | 2 |
| Number of decomposed relations | 2 |
| Both resulting relations in BCNF | Yes |
| Lossless join | Yes |
| Dependency preservation | No |
| Additional enforcement required | Yes |

The decomposition is lossless but not
dependency-preserving.

The non-preserved functional dependency requires
additional cross-table enforcement through a
database trigger or a controlled procedure.

This exercise demonstrates the trade-off between
BCNF normalization and dependency preservation.