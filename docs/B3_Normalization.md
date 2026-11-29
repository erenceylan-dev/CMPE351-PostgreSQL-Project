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

Therefore:

```text
R(P, S, U)
```

## 2. Functional Dependencies

Based on the given business conditions:

```text
FD1: (P, S) → U

FD2: U → S
```

FD1 means that a performance and section combination determines exactly one usher.

FD2 means that an usher always determines the section in which they work.

## 3. Candidate Key Analysis

### 3.1 First Candidate Key

Consider:

```text
K1 = {P, S}
```

Attribute closure:

```text
{P, S}+ = {P, S, U}
```

Using FD1, the usher is determined.

Since the closure contains all attributes, `{P, S}` is a superkey.

Minimality:

```text
{P}+ = {P}

{S}+ = {S}
```

Neither individual attribute determines the complete relation.

Therefore:

```text
K1 = (performance_code, section_code)
```

is a candidate key.

### 3.2 Second Candidate Key

Consider:

```text
K2 = {P, U}
```

Attribute closure:

```text
{P, U}+ = {P, U, S}
```

Using FD2, the usher determines the section.

The closure contains all attributes.

Minimality:

```text
{P}+ = {P}

{U}+ = {U, S}
```

Neither individual attribute determines the complete relation.

Therefore:

```text
K2 = (performance_code, usher_id)
```

is also a candidate key.

### 3.3 All Candidate Keys

| Candidate Key | Attribute Closure | Minimal |
|---|---|---|
| {P, S} | {P, S, U} | Yes |
| {P, U} | {P, S, U} | Yes |

Since P does not appear on the right-hand side of any supplied functional dependency, every candidate key must contain P.

P alone is insufficient, while adding either S or U determines the complete relation.

Therefore, the only candidate keys are:

```text
(P, S)

(P, U)
```

All three attributes are prime attributes because each belongs to at least one candidate key.

## 4. Third Normal Form (3NF)

A relation satisfies Third Normal Form if, for every non-trivial functional dependency X → A, at least one of the following conditions holds:

1. X is a superkey.
2. A is a prime attribute.

### Evaluation of FD1

```text
(P, S) → U
```

The determinant `(P, S)` is a candidate key.

Therefore, FD1 satisfies 3NF.

### Evaluation of FD2

```text
U → S
```

U is not a superkey because:

```text
{U}+ = {U, S}
```

However, S is a prime attribute because it belongs to the candidate key `(P, S)`.

Therefore, FD2 also satisfies 3NF.

Under the supplied functional dependencies, the relation satisfies Third Normal Form.

## 5. Boyce-Codd Normal Form (BCNF)

A relation satisfies BCNF if the determinant of every non-trivial functional dependency is a superkey.

| Dependency | Determinant | Superkey | BCNF |
|---|---|---|---|
| (P, S) → U | (P, S) | Yes | Satisfied |
| U → S | U | No | Violated |

The dependency:

```text
U → S
```

violates BCNF because U is not a superkey.

Therefore:

```text
The original relation is in 3NF but not in BCNF.
```

## 6. BCNF Decomposition

The violating dependency is:

```text
usher_id → section_code
```

The original relation is decomposed into two relations.

### Relation 1: Usher_Section

```text
Usher_Section(
    usher_id PK,
    section_code
)
```

Functional dependency:

```text
usher_id → section_code
```

The determinant is the primary key.

Therefore, this relation satisfies BCNF.

### Relation 2: Performance_Usher

```text
Performance_Usher(
    performance_code PK,
    usher_id PK, FK