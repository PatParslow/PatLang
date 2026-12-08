@runtime
Feature: five ownership rules, and no others (spec 2.2)

  Scenario: a call returns a value its caller owns
    Given a runtime function returning one of its arguments unchanged
    When it is called with a fresh string and the caller releases its own copy of the argument
    Then the returned string is still readable, and its count is 1

  Scenario: a copy of a local takes its own reference
    Given s = "a" + "b", t = s, then s is rebound
    When t is read
    Then it is "ab"

  Scenario: a structure owns what it holds, and releases it when freed
    Given a list holding a fresh string, the only reference to that string
    When the list is released
    Then the string's block is back on its free list

  Scenario: overwriting a slot releases what it held
    Given an object field holding a fresh string, overwritten with another
    When the first string's count is read
    Then its block has been freed

  Scenario: an inline value has nothing to count
    Given an int, a float, a bool and unit
    When each is retained and released ten times
    Then no heap block is touched and no count changes

  Scenario: a slot that only ever holds an inline value is never tested for a heap block
    Given a function whose locals only ever hold machine words, and one whose local once holds a string
    When their generated code is inspected
    Then the first tests no type word's heap bit, the second still does, and they print 342 and 4

  Scenario: an operator on two values known to be ints is the machine operation alone
    Given functions comparing and or-ing locals set only from machine words, comparing two bools so set, comparing a parameter after its require says it is an int, comparing such a bool with an int, comparing a parameter before its require, and comparing a local set on one path only
    When their generated code is inspected
    Then the first three call no operator's function, the others still call op_eq or op_lt, and they print what they did, then stop

  Scenario: arithmetic whose result certainly fits in an int has no overflow test
    Given a loop counting up under a bound that is an int, arithmetic on a word masked to 255, a sum of two such results from calls, and adding 1 to any int
    When their generated code is inspected
    Then the first three test for no overflow and call no operator's function, the last still tests for overflow, and they print what they did
    And the allocator's rt_alloc and rt_free test for no overflow

  Scenario: moves through temporaries are not emitted where the values are inline
    Given a loop counting up to a bound that is an int, a loop whose test is kept in a local read twice, and a local set on one path only
    When their generated code is inspected
    Then the first loop's test is a compare and a jump and its body adds to i where it stands, the second still makes its bool, and the third stops reading a unit

  Scenario: a local that only ever holds an int lives in a register
    Given functions looping over ints, one calling another that uses the same registers, one with no int local, and one a stop unwinds through
    When their generated code is inspected
    Then the int locals are in registers, a loop over ints reaches no slot in the frame, the function with none saves none, and they print what they did

  Scenario: a vec joins the cycle registry only once it holds a value that holds values
    Given vecs given ints and strings, an object, a list holding an object by vec_set, and such a list by vec_extend, then dropped
    When the cycle collector's registry is counted after each
    Then the vec of ints and strings adds nothing, each of the others adds one, once however often it is given such values, and dropping them all leaves the registry as it was

  Scenario: every ownership fact the compiler uses comes from these rules
    Given the compiler's source
    When it is searched for lists of runtime function names
    Then there are none: each function's ownership summary is derived from its own source
