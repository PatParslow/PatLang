Feature: tls package: signing for a TLS server's CertificateVerify, with ECDSA P-256 and RSA-PSS
  A server proves it holds its certificate's key by signing the handshake.
  With a P-256 key it signs with ECDSA and SHA-256. The nonce k is derived
  from the private key and the message's hash (RFC 6979 section 3.2,
  HMAC-SHA-256), so signing needs no random source and a repeated or
  guessable k cannot give the key away. The key, k and the arithmetic on
  them are modints: k times the generator is the Montgomery ladder ECDHE
  uses, and k's inverse modulo n is a power with a public exponent, so no
  step's time or address depends on the key. The known answers are RFC
  6979's appendix A.2.5; Python's cryptography checks signatures made under
  random keys.

  With an RSA key it signs with RSA-PSS, SHA-256 and MGF1, its salt as long
  as the hash (rsa_pss_rsae_sha256, RFC 8446 4.2.3; RFC 8017 8.1.1). The
  encoded message raised to the private exponent is found by the Chinese
  remainder theorem: powers modulo the primes, which are secret moduli, with
  dp and dq as modint exponents, so neither the primes nor the exponents
  steer a branch or an address. s^e is checked to be the message before the
  signature leaves the class, and on a fault the power is taken modulo n
  with d. With a given salt the signature is fixed: the oracle's own RFC 8017
  encoding and Python's pow give the same bytes.

  Scenario: RFC 6979's P-256 key signs "sample" and "test" with SHA-256 as the RFC gives
    Given the P-256 private key "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721"
    Then its public key is x "60fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6" and y "7903fe1008b8bc99a41ae9e95628bc64f2f1b20c2d7e9f5177a3c294d4462299"
    And signing "sample" uses k "a6e3c57dd01abe90086538398355dd4c3b17aa873382b0f24d6129493d8aad60" and gives r "efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716" and s "f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8"
    And signing "test" uses k "d16b6ae827f17175e040871a1c7ec3500192c4c92677336ec2537acaee0008e0" and gives r "f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367" and s "019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083"

  Scenario: signatures under random keys verify with cryptography and with tls_ecdsa_verify
    Then for random private keys and messages of lengths 0, 1, 55, 64 and 200, each signature verifies with cryptography and with tls_ecdsa_verify, and is refused by both for the message changed

  Scenario: a candidate k is taken exactly when it is in [1, n - 1]
    Then of 0, 1, n - 2, n - 1, n, n + 1 and 2^256 - 1 as 32 bytes, exactly 1, n - 2 and n - 1 are in range

  Scenario: RSA-PSS with a given salt signs as RFC 8017's encoding and Python's pow do
    Then leaf_rsa.key signs messages of lengths 0, 1, 55, 64 and 200 with the salt 00 01 .. 1f as the oracle does

  Scenario: RSA-PSS signatures with random salts verify with cryptography and with tls_rsa_pss_verify
    Then for leaf_rsa.key and a new 3072-bit key, each signature of messages of lengths 0, 1 and 200 verifies with cryptography and with tls_rsa_pss_verify, is refused by both for the message changed, and differs from a second signature of the same message

  Scenario: the Chinese remainder theorem's power is m^d modulo n
    Then for leaf_rsa.key and a new 3072-bit key, and m of 0, 1, 2, n - 1 and a random number below n, the power by the primes is m^d modulo n

  Scenario: a fault in the power by the primes is found, and the signature is made modulo n
    Then leaf_rsa.key with the last byte of dp, and then of qinv, changed signs a message with the salt 00 01 .. 1f as the oracle does with the key as it is

  Scenario: the fault check's test of zero
    Then for moduli of 2048, 1001 and 64 bits, of 0, 1, 2^31, 2^32, n - 1 and 2^(bits - 2), only 0 is found to be 0
