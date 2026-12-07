Feature: units package: quantities in SI and imperial units, their dimensions checked as they are combined
  A quantity is a number and a dimension, the exponents of SI's seven base
  units. Arithmetic combines dimensions, adding or comparing two quantities
  of different dimensions stops the program naming both, and conversions
  between units of one dimension are exact wherever their inputs are.

  Scenario: a mass times an acceleration is a force, in newtons
    Given the program
      """
      include "{root}/packages/units/units.patlang"
      let m = qty(2, "kg")
      let a = qty(981/100, "m/s^2")
      let f = q_expect(m * a, "N")
      print(q_text(f))
      print(q_is(f, "kg m s^-2"))
      print(q_is(f, "J"))
      """
    When it runs interpreted and compiled
    Then both print
      """
      19.62 N
      true
      false
      """

  Scenario: a distance over a time is a speed, and converts between units of speed
    Given the program
      """
      include "{root}/packages/units/units.patlang"
      let v = qty(100, "km") / qty(2, "h")
      print(q_unit(v))
      print(q_in(v, "km/h"))
      print(q_text_in(qty(60, "mph"), "km/h"))
      print(q_text(qty(5, "m/s") * qty(4, "s")))
      """
    When it runs interpreted and compiled
    Then both print
      """
      m s^-1
      50
      96.56064 km/h
      20 m
      """

  Scenario: imperial units are exact multiples of SI ones
    Given the program
      """
      include "{root}/packages/units/units.patlang"
      print(q_in(qty(1, "mi"), "km") == 1609344 / 1000000)
      print(q_text_in(qty(1, "mi"), "km"))
      print(q_in(qty(1, "lb"), "kg"))
      print(q_equal(qty(12, "in"), qty(1, "ft")))
      print(q_equal(qty(3, "ft"), qty(1, "yd")))
      print(q_equal(qty(14, "lb"), qty(1, "st")))
      print(q_text_in(qty(1, "gal"), "L"))
      print(q_text_in(qty(1, "gal_us"), "L"))
      print(q_text_in(qty(1, "psi"), "kPa"))
      print(q_text_in(qty(100, "kg"), "lb"))
      """
    When it runs interpreted and compiled
    Then both print
      """
      true
      1.609344 km
      45359237/100000000
      true
      true
      true
      4.54609 L
      3.785411784 L
      6.894757293168361 kPa
      220.46226218487757 lb
      """

  Scenario: temperatures convert between scales whose zeros differ
    Given the program
      """
      include "{root}/packages/units/units.patlang"
      print(q_in(qty(20, "degC"), "degF"))
      print(q_in(qty(212, "°F"), "°C"))
      print(q_in(qty(0, "degC"), "K"))
      print(q_text(qty(30, "degC") - qty(20, "degC")))
      """
    When it runs interpreted and compiled
    Then both print
      """
      68
      100
      5463/20
      10 K
      """

  Scenario: prefixes go on SI's units, and a whole name is read before a prefix
    Given the program
      """
      include "{root}/packages/units/units.patlang"
      print(q_in(qty(1, "kWh"), "MJ"))
      print(q_text(qty(3, "mA") * qty(2, "kohm")))
      print(q_in(qty(1, "min"), "s"))
      print(q_in(qty(1, "Pa"), "N/m^2"))
      print(q_in(qty(250, "µm"), "mm"))
      """
    When it runs interpreted and compiled
    Then both print
      """
      18/5
      6 V
      60
      1
      1/4
      """

  Scenario: a quantity with no dimension left is a plain number
    Given the program
      """
      include "{root}/packages/units/units.patlang"
      let r = qty(3, "m") / qty(150, "cm")
      print(r)
      print(type_of(r))
      print(q_text(q_sqrt(qty(16, "m^2"))))
      print(q_text(q_pow(qty(3, "s"), 2)))
      """
    When it runs interpreted and compiled
    Then both print
      """
      2
      int
      4 m
      9 s^2
      """

  Scenario: quantities of one dimension compare, and 0 compares with any
    Given the program
      """
      include "{root}/packages/units/units.patlang"
      print(qty(1, "ft") < qty(1, "m"))
      print(qty(1, "kg") >= qty(2, "lb"))
      print(qty(5, "N") > 0)
      print(q_text(qty(5, "N") + 0))
      """
    When it runs interpreted and compiled
    Then both print
      """
      true
      true
      true
      5 N
      """

  Scenario: a number on the left of a quantity
    Given the program
      """
      include "{root}/packages/units/units.patlang"
      print(q_text(2 * qty(3, "m")))
      print(q_text(1 / qty(4, "s")))
      print(q_text(0 + qty(3, "m")))
      print(0 < qty(3, "m"))
      print("speed: " + qty(3, "m/s"))
      print(qty(2, "N") + " of thrust")
      """
    When it runs interpreted and compiled
    Then both print
      """
      6 m
      0.25 s^-1
      3 m
      true
      speed: 3 m s^-1
      2 N of thrust
      """

  Scenario: adding quantities of different dimensions stops the program, naming both
    Given the program
      """
      include "{root}/packages/units/units.patlang"
      print(q_text(qty(5, "m") + qty(1, "s")))
      """
    When it runs interpreted and compiled
    Then both stop, saying
      """
      units: cannot add m and s
      """

  Scenario: a number added to a quantity stops the program
    Given the program
      """
      include "{root}/packages/units/units.patlang"
      print(q_text(5 + qty(1, "s")))
      """
    When it runs interpreted and compiled
    Then both stop, saying
      """
      units: cannot add s and 1
      """

  Scenario: a result of the wrong dimension stops at q_expect
    Given the program
      """
      include "{root}/packages/units/units.patlang"
      let e = q_expect(qty(2, "kg") * qty(3, "m/s"), "J")
      """
    When it runs interpreted and compiled
    Then both stop, saying
      """
      units: expected a quantity in J (kg m^2 s^-2), got kg m s^-1
      """

  Scenario: a unit nothing names stops the program, naming it
    Given the program
      """
      include "{root}/packages/units/units.patlang"
      let x = qty(3, "furlong")
      """
    When it runs interpreted and compiled
    Then both stop, saying
      """
      units: no unit is called "furlong" (in "furlong")
      """
