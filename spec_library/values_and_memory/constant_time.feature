@language
Feature: the constant-time check (spec 1.14 and 2.7)

  Scenario: modint arithmetic, inverses, powers and word operations depend on the modulus alone
    Given a program that adds, subtracts, multiplies, divides, negates and raises modints to powers modulo 2^255 - 19 and modulo 2^32 * 3, and rotates, shifts and combines words modulo 2^32, comparing them only in asserts
    When the constant-time check reads it
    Then it reports nothing and exits 0

  Scenario: a power with a secret modint exponent depends on the moduli alone
    Given a program raising modints modulo a 255-bit prime and modulo 2^32 to modint exponents modulo 2^8, 2^64, 2^256, the prime and the prime less 1, comparing the results only in asserts
    When the constant-time check reads it
    Then it reports nothing about the exponents and exits 0

  Scenario: arithmetic modulo a secret modulus depends on its declared length alone
    Given a program making a secret modulus of 255 bits from a modint, and adding, multiplying, dividing, raising to powers and converting modulo it, comparing the results only in asserts
    When the constant-time check reads it
    Then it lists the modulus's check as declared by the program, reports nothing, and exits 0

  Scenario: a branch on whether two modints are equal is reported
    Given a program with if a == b, for modints a and b
    When the constant-time check reads it
    Then it reports a branch deciding on a secret, and exits 1

  Scenario: arithmetic on, and an address from, a word of a residue are reported
    Given a program reading a word of a modint's residue from its block, adding 1 to it, and reading memory at it
    When the constant-time check reads it
    Then it reports arithmetic on a secret integer and an address computed from a secret, and exits 1

  Scenario: a residue leaving the class is reported
    Given a program printing mod_value of a modint
    When the constant-time check reads it
    Then it reports the residue leaving the class, and exits 1

  Scenario: a residue the program declares public with mod_reveal is listed, not reported
    Given a tag check whose verdict is made public with mod_reveal
    When the constant-time check reads it
    Then it lists the reveal as declared by tag_matches, reports nothing, and exits 0

  Scenario: places come first as reached, and declared reveals after them, sorted
    Given a program in which zeta reveals a residue, then a branch decides on a secret, then alpha reveals one
    When the constant-time check reads it
    Then it prints the branch, then alpha's reveal, then zeta's, and exits 1

  Scenario: ChaCha20-Poly1305 seals and opens with no value-dependent step but its declared verdict
    Given AEAD_CHACHA20_POLY1305 from the aead package sealing and opening a text under a secret key
    When the constant-time check reads it
    Then it lists the tag check's verdict as declared by chacha20_poly1305_check, reports nothing, and exits 0

  Scenario: AES-128-GCM seals and opens with no value-dependent step but its declared verdict
    Given AES-128-GCM from the aead package, its S-box computed, sealing and opening a text under a secret key
    When the constant-time check reads it
    Then it lists the tag check's verdict as declared by aes128_gcm_check, reports nothing, and exits 0

  Scenario: ECDHE on P-256 has no value-dependent step but its declared reveals
    Given the tls package's P-256 key share and shared secret, by a ladder over a secret scalar
    When the constant-time check reads it
    Then it lists the public key, the peer's point being on the curve, and the result not being infinity as declared reveals, reports nothing, and exits 0

  Scenario: ECDSA signing on P-256 has no value-dependent step but its declared reveals
    Given the tls package's ECDSA signing, RFC 6979's nonce and k times the generator, under a secret key
    When the constant-time check reads it
    Then it lists whether a candidate k is in range, the message's hash, and r and s as declared reveals, reports nothing, and exits 0

  Scenario: RSA-PSS signing by the Chinese remainder theorem has no value-dependent step but its declared reveals
    Given the tls package's RSA-PSS signing under leaf_rsa.key's secret parts, by powers modulo the secret primes, checked for a fault, and modulo n with d where one is found
    When the constant-time check reads it
    Then it lists the primes' lengths, the message's hash, the fault check's verdict, the signature and the key reader's P-256 public key as declared reveals, reports nothing, and exits 0

  Scenario: the TLS 1.3 key schedule has no value-dependent step
    Given HKDF-Extract, Derive-Secret and HKDF-Expand-Label from the tls package, with SHA-256 and SHA-384, on a secret shared secret
    When the constant-time check reads it
    Then it reports nothing in the key schedule and exits 0

  Scenario: X25519, Ed25519 key making and Ed25519 signing have no value-dependent step
    Given a program that agrees an X25519 secret, makes an Ed25519 key and signs a message, all written in PatLang on modints
    When the constant-time check reads it
    Then it reports nothing in them and exits 0

  Scenario: a program that signs with Ed25519 and verifies the signature reports nothing but verification's declared reveals
    Given a program that makes an Ed25519 key, signs a message and verifies the signature, all written in PatLang on modints
    When the constant-time check reads it
    Then it lists the reads of the public key and signature as declared by ed_decode and cv_int, reports nothing, and exits 0

  Scenario: a stream cipher's round on 32-bit modints has no value-dependent step, and a branch on one of their bits is reported
    Given ChaCha20's quarter round on modints modulo 2^32, and a program with an if on such a modint's low bit
    When the constant-time check reads each
    Then it reports nothing in the round and exits 0, and reports the branch and exits 1

  Scenario: a word marked secret with ct_secret_word is the same word, followed as a secret
    Given a program that marks the int 42 secret with ct_secret_word, and prints "the same" if it is still 42 and "even" if its low bit is 0
    When it runs, and when the constant-time check reads it
    Then it prints both, and the check reports a branch deciding on a secret and exits 1
