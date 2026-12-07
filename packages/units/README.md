# units

Physical quantities in SI and imperial units. A quantity is a number and a
dimension, and the dimensions are checked as quantities are combined: a mass
times an acceleration is a force, and adding a length to a time stops the
program.

```patlang
include "../packages/units/units.patlang"

let m = qty(2, "kg")
let a = qty(9.81, "m/s^2")
let f = q_expect(m * a, "N")              # stops unless m * a is a force
print(q_text(f))                          # 19.62 N
print(q_in(qty(60, "mph"), "km/h"))       # 301752/3125
print(q_text_in(qty(60, "mph"), "km/h"))  # 96.56064 km/h
print(q_text(2 * qty(3, "ft")))           # 1.8288 m
print(q_text_in(qty(100, "degC"), "degF"))  # 212 degF
```

## Quantities

A quantity's dimension is seven exponents, one for each of SI's base units:
the metre, kilogram, second, ampere, kelvin, mole and candela. Its number is
held in SI's coherent unit for that dimension, so `qty(3, "ft")` is held as
1143/1250 m. Every imperial unit here is an exact multiple of an SI one, so a
quantity made from an exact number (an int or a rational) stays exact through
any conversion.

- `qty(value, unit)` makes a quantity: `qty(3, "ft")`, `qty(9.81, "m/s^2")`,
  `qty(20, "degC")`.
- `q_in(x, unit)` gives x as a number of that unit. The unit must have x's
  dimension.
- `q_text(x)` writes x in SI units: `"19.62 N"`, `"10.43... m s^-1"`. A
  dimension SI names (N, Pa, J, W, C, V, ohm, F, Wb, T, H, S) is written by
  that name, and any other in base units. A plain number is written as it is.
- `q_text_in(x, unit)` writes x in the unit given.
- `q_unit(x)` is the SI unit `q_text` would use, and `q_dims(x)` the seven
  exponents as a list.
- `q_is(x, unit)` tells whether x has the unit's dimension. `q_expect(x, unit)`
  gives x back if it has, and otherwise stops the program, naming both
  dimensions: `units: expected a quantity in N (kg m s^-2), got kg m s^-1`.
- `q_equal(a, b)` is true for one dimension and one value.
- `q_pow(x, n)` raises x to an integer power, `q_sqrt(x)` takes a square root
  (every exponent must be even) and `q_abs(x)` the absolute value. Each also
  takes a plain number.

## Operators

- `*` and `/` take quantities and numbers on either side: `2 * qty(3, "ft")`
  and `qty(3, "ft") * 2` are both 1.8288 m. A result with no dimension left
  is a plain number, so `qty(1, "km") / qty(1, "m")` is 1000.
- `+`, `-`, `<`, `>`, `<=` and `>=` take two quantities of one dimension. Any
  other pair stops the program, naming both dimensions (`units: cannot add m
  and s`). The number 0 stands for a quantity of any dimension, so a sum can
  start from 0 and `x > 0` works for any x. Any other plain number added to a
  quantity stops the program.
- A text on either side of `+` is joined to the quantity's `q_text`.

A number on the left of a quantity reaches the quantity's class through
operators on the right (`* on the right`, spec 1.4), and the class works out
`left * self` itself, so nothing assumes multiplication commutes.

## Unit texts

A unit text is symbols multiplied by a space, `*` or `.`, each divided by the
symbol after a `/`, with optional integer powers: `"kg m/s^2"`, `"N*m"`,
`"km/h"`, `"m^-1"`, `"1/s"`.

- SI's base and named units: m, kg, g, s, A, K, mol, cd, Hz, N, Pa, J, W, C, V,
  ohm or Ω, S, F, Wb, T, H, lm, lx, Bq, Gy, Sv, kat and rad.
- Others in use with SI: min, h, day, L or l, t (the tonne), ha, bar, eV, Wh
  and deg (the degree of angle).
- Imperial and US: in, ft, yd, mi, nmi, acre, lb, oz, st (the stone), ton (the
  long ton, 2240 lb), gal and pt (imperial), floz, gal_us, pt_us, mph, kn, lbf,
  psi, hp, BTU, cal, and R or degR (the Rankine degree).
- SI's prefixes, from y to Y, with u or µ for micro, go on the SI units above
  but rad, and on L, bar, eV, Wh and cal: `km`, `mg`, `kWh`, `MJ`, `µs`. A
  whole name is read before a prefix, so `min` is a minute and `Pa` a pascal.
  The kilogram's prefixes go on the gram.

Temperatures on a scale whose zero is not absolute zero, degC or °C and degF or
°F, are read and written only alone: `qty(20, "degC")` is 293.15 K, and a
difference of two temperatures is in kelvins.

A unit no name matches stops the program, naming it.

## Tests

`spec/units.feature` holds the scenarios. Each carries its program and what it
prints. Run them from the repository root:

```
self_hosting/build/v2_interp.exe packages/units/spec/run_spec.patlang
```

The gates run them as the `units` suite.
