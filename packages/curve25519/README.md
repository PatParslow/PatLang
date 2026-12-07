# curve25519

X25519 key agreement (RFC 7748) and Ed25519 signatures (RFC 8032), on modints
(spec 1.14). Key agreement, key making and signing pass the constant-time check
(spec 2.7): every secret is a modint, and the ladders choose their points by
arithmetic on each scalar bit, never by a branch. Verifying works on public
values, and its reads of them are listed by the check as declared reveals.

It depends on the sha512 package. The tls package uses it for x25519 key
shares, and the trust package for signing and checking package releases.

```patlang
include "../packages/curve25519/curve25519.patlang"

# RFC 7748 section 6.1
let a = cv_hex_bytes("77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a")
let b = cv_hex_bytes("5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb")
let nine = cv_hex_bytes("0900000000000000000000000000000000000000000000000000000000000000")
let shared = x25519(a, x25519(b, nine))
print(cv_hex(shared))   # 4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742

# RFC 8032 section 7.1, TEST 1
let seed = cv_hex_bytes("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60")
let pk = ed25519_public(seed)
let sig = ed25519_sign(seed, [])
print(ed25519_verify(pk, [], sig))   # true
```

Keys, scalars, shared secrets, messages and signatures are lists of bytes,
each a modint modulo 256. Field elements are modints modulo p = 2^255 - 19,
and scalars modints modulo the group order L.

## Functions

- `x25519(k, u)` multiplies the u-coordinate `u` by the scalar `k`, both 32
  bytes, giving 32 bytes. With `u` the base point 9 it makes a public key, and
  with a peer's public key the shared secret.
- `ed25519_public(seed)` makes the 32-byte public key of a 32-byte seed.
- `ed25519_sign(seed, msg)` gives the 64-byte signature of a message.
- `ed25519_verify(pk, msg, sig)` gives `true` or `false`. A key or signature
  of the wrong length, or one that does not decode, gives `false`.
- `cv_hex_bytes(text)` reads hex into bytes, and `cv_hex(bytes)` writes them;
  `cv_byte(x)` makes one byte modint, and `cv_fe(x)` one field element.

## Tests

`spec/curve25519.feature` runs RFC 7748's X25519 vectors and Diffie-Hellman
exchange, every Ed25519 vector of RFC 8032 section 7.1, and Wycheproof's
Ed25519 set (in `spec/data/`): every valid signature verifies and every
invalid one is refused. From the repository root:

```
self_hosting/build/v2_interp.exe packages/curve25519/spec/run_spec.patlang
```

The constant-time check runs over it as the `ct_curve25519` fixture of the
values-and-memory suite.
