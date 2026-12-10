Feature: tls package: a server's private key and certificate chain, read from PEM
  A TLS server is given its certificate chain and its private key as PEM
  text, the forms a certificate authority's tools and OpenSSL write: a chain
  of CERTIFICATE blocks, leaf first, and a key as PKCS#8 (PRIVATE KEY,
  RFC 5208), SEC1 (EC PRIVATE KEY, RFC 5915) or PKCS#1 (RSA PRIVATE KEY,
  RFC 8017 appendix A.1.2). A key that does not match the leaf's public key
  is refused before any connection is taken. The test keys are the test
  PKI's (spec/make_certs.py); Python's cryptography writes them in the other
  forms.

  Scenario: each test leaf's key reads in each form and matches its certificate
    Then leaf_ec.key reads as a P-256 key matching leaf_ec, as PKCS#8 and as SEC1
    And leaf_rsa.key reads as an RSA key matching leaf_rsa, as PKCS#8 and as PKCS#1

  Scenario: an RSA key holds its secret parts as bytes, each as long as its modulus
    Then leaf_rsa.key and a new 3072-bit key read with d as long as n, p, dp and qinv as long as p, and q and dq as long as q, each as big-endian bytes, and the primes' lengths in bits, as cryptography reads them

  Scenario: a chain reads as its certificates, leaf first
    Then leaf_ec.pem followed by chain_ec.pem reads as leaf_ec.der then inter.der

  Scenario: a key and chain that cannot serve are refused, each saying why
    Then each pairing is refused, its reason starting as given (chain, key, reason):
      """
      leaf_ec.pem | other.key | the private key does not match the certificate
      leaf_rsa.pem | leaf_ec.key | the private key does not match the certificate
      leaf_ec.pem | encrypted | the private key is encrypted
      leaf_ec.pem | p384 | the private key is not a P-256 or RSA key
      leaf_ec.pem | leaf_ec.pem | no private key
      leaf_ec.key | leaf_ec.key | no certificate
      """

  Scenario: malformed keys are refused, never stopping the program
    Then 300 copies of leaf_ec.key and leaf_rsa.key with a base64 character changed, a line removed, or the end cut off each read as a key or are refused, and the program goes on
