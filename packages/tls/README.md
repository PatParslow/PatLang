# tls

A TLS 1.3 client and server (RFC 8446) and the cryptography they need,
written on modints (spec 1.14) so that the constant-time check (spec 2.7)
follows every secret, from the key share to the traffic keys and the
server's signature. Their paths through the secrets pass that check. The
package installer fetches packages over HTTPS with the client.

It depends on the aead package (ChaCha20-Poly1305 and AES-128-GCM, for its
records), the sha512 package (SHA-384) and the curve25519 package (x25519 key
shares).

```patlang
include "../packages/tls/tls.patlang"

tcp_allow_remote()      # needed to reach a host other than this machine (spec 1.8)
let r = tls_https_get("https://example.org/", [], 1000000)
if r[0] == "ok" then
  print(r[1])           # the status, 200
  # r[2] is the body, a list of bytes
else
  print(r[1] + ": " + r[2])
end
```

## HTTPS (`https.patlang`)

`tls_https_get(url, roots, max_bytes)` gives `["ok", status, body]` or
`["err", code, why]`, the codes being `url`, `connect`, `tls`, `protocol`,
`too-large` and `redirects`. `roots` is a list of DER certificates to trust,
or `[]` for the system's. `max_bytes` bounds the whole response, head and
body. It speaks HTTP/1.0, so a body is its Content-Length or everything up to
the close, never chunked. It follows up to five redirects to https URLs. The
full HTTP client is `self_hosting/lib/http_client.patlang`, which a package
cannot include once installed elsewhere.

## The client (`tls13.patlang`)

- `tls13_new(io, host)` makes a client over an io, `tls_io_tcp(conn)` for a
  TCP connection or `tls_io_script(server_bytes)` for tests. Before the
  handshake a program may set its `roots` (`[]` for the system's) and `now`
  (the Unix seconds certificates are checked at).
- `tls13_handshake(c)` gives `["ok"]` or `["err", "tls", why]`.
- `tls13_send(c, bytes)` sends application data; `tls13_recv(c)` gives
  `["data", bytes]`, `["eof"]` or `["err", "tls", why]`; `tls13_close(c)`
  sends close_notify.

It offers TLS 1.3 alone, with TLS_CHACHA20_POLY1305_SHA256 and then
TLS_AES_128_GCM_SHA256; x25519, and P-256 after a HelloRetryRequest asks for
it; server signatures by RSA-PSS with SHA-256 and ECDSA on P-256 and P-384; and
ALPN http/1.1. There is no resumption, no 0-RTT and no client certificate. The
server's certificates are always checked, against the system's roots unless
roots are given. Decrypted data is revealed (`mod_reveal`) once its record's
tag is right, and the constant-time check lists each such reveal as declared.
Keys and secrets stay modints.

## The server (`server13.patlang`)

```patlang
include "../packages/tls/tls.patlang"

let creds = tls_server_credentials(bytes_to_list(read_file_raw("chain.pem")), bytes_to_list(read_file_raw("key.pem")))
if creds[0] != "ok" then
  print(creds[2])           # no certificate, an encrypted key, a key that does not match...
else
  tcp_allow_incoming()      # to take connections from other machines (spec 1.8)
  let port = tcp_listen_incoming(8443)
  let conn = tcp_accept(port)
  let s = tls13_server_new(tls_io_tcp(conn), creds[1])
  let h = tls13_server_handshake(s)
  if h[0] == "ok" then
    let got = tls13_recv(s)  # ["data", bytes], ["eof"] or ["err", "tls", why]
    tls13_send(s, tls_text_bytes("hello"))
    tls13_close(s)
  end
  tcp_close(conn)
end
```

- The chain file holds the certificates leaf first, as a certificate
  authority issues them; the key is PKCS#8, SEC1 or PKCS#1 PEM, unencrypted
  (`keys.patlang`).
- `tls13_server_new(io, creds)` makes a server; before the handshake a
  program may set its `suites` (`[4867, 4865]`: ChaCha20-Poly1305, then
  AES-128-GCM), `groups` (`[29, 23]`: x25519, then P-256) and `alpn`
  (`["http/1.1"]`), each in its order of preference.
- `tls13_server_handshake(s)` gives `["ok"]` or `["err", "tls", why]`, having
  sent the client an alert. Afterwards `s.sni` is the name the client asked
  for and `s.alpn_chosen` the protocol agreed. A key share the client sent
  for one of the groups is used as it is; otherwise a HelloRetryRequest asks
  for one.
- It speaks TLS 1.3 alone and signs with its key (`sign.patlang`): ECDSA
  P-256 for a P-256 key, RSA-PSS (rsa_pss_rsae_sha256) for an RSA one. A
  client that does not take that scheme is refused. There are no session
  tickets, no resumption, no 0-RTT and no client certificates.
- A handshake between this client and this server takes about 2 seconds,
  compiled; the server's own part is mostly its signature.

## The cryptography

Each file is usable on its own. Keys, data and results are lists of bytes.
The AEADs, ChaCha20-Poly1305 and AES-128-GCM, are the aead package's
(`packages/aead/README.md`).

- `sha256m.patlang` and `kdf.patlang`: SHA-256 on modint words, and HMAC,
  HKDF (RFC 5869) and TLS 1.3's HKDF-Expand-Label and Derive-Secret over
  SHA-256 or SHA-384: `tls_hash(alg, bytes)`, `tls_hmac`,
  `tls_hkdf_extract`, `tls_hkdf_expand`, `tls_expand_label` and
  `tls_derive_secret`, with `alg` `"sha256"` or `"sha384"`. The sha256
  package is the same hash on plain ints, for files and manifests.
- `ecdh.patlang`: ECDHE on P-256, a Montgomery ladder over all 256 bits with
  complete addition formulas, so no branch or address depends on the scalar:
  `tls_p256_public(scalar)` and `tls_p256_shared(scalar, peer)`. A peer's
  share that is not on the curve gives `[]`.
- `sig.patlang`: the signature checks, on public data: RSA PKCS#1 v1.5,
  RSA-PSS, and ECDSA on P-256 and P-384 (`tls_rsa_pkcs1_verify`,
  `tls_rsa_pss_verify`, `tls_ecdsa_verify`).
- `sign.patlang`: ECDSA signing on P-256 with SHA-256, for a server's
  CertificateVerify: `tls_ecdsa_sign(d, msg)` gives `[r, s]` under the
  32-byte private key `d`. Its nonce is RFC 6979's, derived from the key and
  the hash, so signing needs no random source; k times the generator is
  `ecdh.patlang`'s ladder. Signing passes the constant-time check, whether a
  candidate nonce is in range and r and s being its declared reveals. A
  signature costs about a second, compiled, nearly all of it the ladder.
  With an RSA key it signs with RSA-PSS, SHA-256 and a 32-byte salt
  (`tls_rsa_pss_sign(key, msg)`, RFC 8017 8.1.1). m^d modulo n is found by
  the Chinese remainder theorem: powers modulo the primes, which are secret
  moduli (`mod_make_secret`, spec 1.14), with dp and dq as modint
  exponents, whose ladders take the same steps for every exponent of their
  length. s^e is checked to be m modulo n before the signature leaves the
  class, since a fault in one power would give n's factors away; on a fault
  m^d is found modulo n with d. It passes the constant-time check, its
  declared reveals the primes' declared lengths, the fault check's verdict
  and the signature. A 2048-bit signature costs about 0.25 seconds
  compiled, a 3072-bit one about 0.6. The key's secret parts are read from
  PEM once, when the program starts, which is not constant time, and are
  held as bytes, so signing does no integer arithmetic on them.
- `keys.patlang`: a server's credentials from PEM (lists of bytes).
  `tls_server_credentials(chain_pem, key_pem)` gives
  `["ok", [chain, key, leaf]]`, or `["err", "key", why]` when there is no
  certificate or key, the key is encrypted, is neither P-256 nor RSA, or does
  not match the leaf. The chain's CERTIFICATE blocks come leaf first
  (`tls_chain_from_pem`); the key may be PKCS#8, SEC1 or PKCS#1
  (`tls_key_from_pem`). Malformed PEM or DER is refused, never a stop.
  Reading a key is not constant time; it happens once, at start.
- `x509.patlang`: X.509 certificates (RFC 5280). `x509_parse(der)` reads one,
  and `x509_check_chain(leaf, inters, roots, host, now)` checks a chain from
  the server's leaf through its intermediates to a trusted root, matching the
  host against the leaf's DNS names (RFC 6125, one wildcard as the whole
  leftmost label). Revocation is not checked. Malformed DER gives an error,
  never a stop.

## Tests

`spec/` holds a feature file for each part: `hash.feature`, `sig.feature`,
`sign.feature` (RFC 6979's vectors), `keys.feature`, `x509.feature`,
`tls13.feature` (RFC 8448's handshake traces, replayed through a scripted
io), `server.feature`, where a Linux build of `spec/live_client.patlang`
makes the handshake with OpenSSL's `s_server` on this machine's loopback,
under WSL, and `serving.feature`, where the server handshakes with this
client and with Python's `ssl` on loopback, each server in a thread beside
its client, and refuses scripted ClientHellos.
From the repository root:

```
self_hosting/build/v2_interp.exe packages/tls/spec/run_spec.patlang
```

The constant-time check runs over the key schedule, ECDSA signing and
RSA-PSS signing as the `ct_kdf`, `ct_ecdsa_sign` and `ct_rsa_pss_sign`
fixtures of the values-and-memory suite, and over the AEADs as the aead package's `ct_aead` and `ct_aes_gcm`. The design
is in `docs/plans/http-tls.md`.
