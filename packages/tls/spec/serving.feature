Feature: tls package: the TLS 1.3 server (RFC 8446)
  A program that takes connections (tcp_listen, or tcp_listen_incoming for
  other machines) makes a server over each, with its credentials
  (keys.feature), and handshakes: it reads the ClientHello, chooses the suite,
  the group and the signature scheme, answers with its ServerHello and its
  encrypted flight (EncryptedExtensions, Certificate, CertificateVerify signed
  with its key, Finished), then checks the client's Finished. After that the
  record layer and application data are the client's. The servers here run
  on this machine's loopback, each in a thread beside the client it serves;
  the refusals are scripted ClientHellos.

  Scenario: our client and our server complete the handshake with each suite, and each reads what the other sent
    Then for ChaCha20-Poly1305 and then AES-128-GCM, a server with leaf_ec and its chain and our client trusting the test root complete the handshake for "localhost", and each reads the other's message

  Scenario: a server that takes P-256 alone asks our client for it with a HelloRetryRequest
    Then a server offering P-256 alone completes the handshake with our client, which offered x25519 first

  Scenario: Python's ssl module completes the handshake with our server
    Then Python's ssl, trusting the test root, reads the server's reply over TLSv1.3 with TLS_CHACHA20_POLY1305_SHA256, then TLS_AES_128_GCM_SHA256

  Scenario: a server with an RSA key signs with RSA-PSS
    Then a server with leaf_rsa and its chain completes the handshake with our client, and Python's ssl reads its reply over TLSv1.3
    And a server with leaf_rsa refuses a ClientHello offering ECDSA P-256 alone, saying the client does not take an RSA-PSS signature

  Scenario: what the server refuses, each saying why
    Then each ClientHello is refused, the reason starting as given (case, reason):
      """
      no TLS 1.3 | the client does not offer TLS 1.3
      suites | no cipher suite in common
      groups | no key share group in common
      signatures | the client does not take an ECDSA P-256 signature
      not a ClientHello | the first message is not a ClientHello
      """
    And a server whose client's Finished does not decrypt refuses it, saying a record did not decrypt
