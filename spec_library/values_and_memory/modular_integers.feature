@language
Feature: integers modulo n (spec 1.14)

  Scenario: a modint is an integer modulo n with the arithmetic of residues
    Given modints made with mod_make, with int and bigint moduli
    When a program prints their class, residues and moduli, their sums, differences, products, quotients, powers and negations, alone and with integers, and compares them, and remakes them modulo other moduli
    Then each prints what the rules of spec 1.14 give

  Scenario: a modint exponent is its residue
    Given bases modulo a 255-bit prime, 7, 2^32 and 3 * 2^32, and modint exponents modulo 2^8, 2^64, 2^100, the prime, the prime less 1, 6, 12, 3 * 2^70 and 1000005
    When a program prints each base to its exponents
    Then each prints the base to the power of the exponent's residue

  Scenario: a modint exponent needs a modint base
    Given pow(5, mod_make(3, 7))
    When it is evaluated
    Then the program stops at that call, naming pow's require clause

  Scenario: a modint modulo a secret modulus has the arithmetic of residues
    Given secret moduli of 127 and 521 bits, made with mod_make_secret from modints modulo 2^128, 2^576 and an odd number
    When a program prints the residues of their sums, differences, products, quotients, powers and negations, alone and with integers, compares them, and remakes them modulo public moduli and back
    Then each residue is the one the public modulus of that value gives

  Scenario: a secret modulus is neither given nor printed
    Given a modint modulo a secret modulus
    When a program asks for its modulus, and prints it
    Then each program stops at that call, naming the modint class

  Scenario: a secret modulus mixes only with modints made from it
    Given two modints, each modulo a secret modulus
    When one is added to a modint of a second secret modulus made from the same residue, and to one of the public modulus of that value
    Then each program stops at the sum, naming the modint class

  Scenario: a secret modulus is odd and as long as declared
    Given mod_make_secret of an even residue, and of a 127-bit residue declared as 128 bits
    When each is called
    Then each program stops, saying the modulus is not odd with exactly the declared number of bits

  Scenario: a modint modulo 2^k is a k-bit word
    Given modints modulo 2^8, 2^32, 2^62 and 2^64
    When a program prints their band, bor, bxor, bnot, shl, shr, rotl and rotr
    Then each prints what the rules of spec 1.14 give for words

  Scenario: a modint modulo 2^k shows the same whatever the runtime holds it as
    Given modints modulo 2^1, 2^8, 2^32, 2^63 and 2^64
    When a program prints every operator on them, alone and with integers, their values, moduli, classes, equality, lists of them, mod_make across moduli, quotients and powers, then mixes two moduli
    Then each engine prints what they printed before such modints were held as words, ending at the mix

  Scenario: mod_reveal gives what mod_value gives
    Given a modint held as a word, one modulo 2^64 above 2^63, and two held in blocks
    When a program prints mod_reveal of each, and whether it equals mod_value of each
    Then each prints the residues, all equal, the 2^64 one a bigint

  Scenario: SHA-256 written on words modulo 2^32 gives the FIPS 180-4 digests
    Given a SHA-256 written in PatLang on modints modulo 2^32
    When a program prints the digests of "abc", the empty message, and the 448-bit and 896-bit messages
    Then each is the digest FIPS 180-4 gives

  Scenario: a modulus below 2 cannot be made
    Given mod_make(3, 1)
    When it is called
    Then the program stops at that call, naming mod_make's require clause

  Scenario: modints with different moduli do not mix
    Given mod_make(1, 7) + mod_make(1, 11)
    When it is evaluated
    Then the program stops at the sum, naming the modint class

  Scenario: a modint does not mix with a float
    Given mod_make(1, 7) + 1.5
    When it is evaluated
    Then the program stops at the sum with a float, naming the modint class

  Scenario: a modint has no order and no remainder
    Given mod_make(1, 7) < mod_make(2, 7), and mod_make(1, 7) % 2
    When each is evaluated
    Then each program stops, naming the modint class

  Scenario: dividing by a modint with no inverse
    Given mod_make(1, 8) / mod_make(2, 8)
    When it is evaluated
    Then the program stops at the quotient, naming the modint class

  Scenario: the bit operators need a modulus that is a power of two, and a count in range
    Given mod_make(1, 7) band mod_make(1, 7), and mod_make(1, 256) shl 9
    When each is evaluated
    Then each program stops at the bit operator, naming the modint class

  Scenario: a bigint beside a modint modulo 2^k is reduced as an int is, at about an int's cost
    Given 64- and 32-bit modints, and bigints at and past 2^64, positive and negative, as masks and as numbers
    When band, bor, bxor, +, - and * take a modint and a bigint, and a mask of all ones is anded 20000 times
    Then each gives what the bigint reduced first gives, and the bigint mask costs at most four times an int mask

  Scenario: shifts and rotations of a modint modulo 2^k are exact at the edges and cost about what bxor does
    Given modints modulo 2^8, 2^32 and 2^64, and the counts 0, 1, k - 1 and k
    When each is shifted and rotated by each count, and shl, shr, rotl and rotr are done 20000 times
    Then each result is the shift or rotation done on the residue and masked to k bits, and each costs at most four times bxor of two such words

  Scenario: the moduli 2^63 and 2^64 cost about what the int ones do
    Given modints modulo 2^8 and 2^64, the moduli 2^62 and 2^64, and the bigints 2^64 and 2^64 + 1
    When mod_modulus, mod_make, a bigint ordered against an int and two short strings compared for equality are each done thousands of times
    Then mod_modulus modulo 2^64 costs at most four times modulo 2^8, mod_make to 2^64 at most four times to 2^62, the ordering at most eight times the string equality, and each gives what it did
