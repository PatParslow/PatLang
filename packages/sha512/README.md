# sha512

SHA-512 and SHA-384 (FIPS 180-4) on modints (spec 1.14). Each 64-bit word is a
modint modulo 2^64, and each byte of the message and of the digest a modint
modulo 256, so the constant-time check (spec 2.7) treats them as secret. Only
the message's length decides how many steps the hash takes. The curve25519
package uses it for Ed25519, and the tls package for SHA-384.

```patlang
include "../packages/sha512/sha512.patlang"

let text = "abc"
let bytes = []
let i = 0
while i < text.length do
  let bytes = list_push(bytes, sha512_byte(char_code(text, i)))
  let i = i + 1
end
let d = sha512(bytes)        # 64 bytes, each a modint modulo 256
print(mod_value(d[0]))       # 221, the 0xdd that FIPS 180-4's digest begins with
print(list_len(sha384(bytes)))   # 48
```

## Functions

- `sha512(bytes)` gives the 64-byte digest of a list of bytes.
- `sha384(bytes)` gives SHA-384's 48-byte digest: SHA-512 from its own initial
  words, cut to 48 bytes.
- `sha512_byte(x)` makes a byte modint from an int, and `sha512_word(x)` a
  word modint.

A digest's bytes are modints. Reading one as a plain number (`mod_value`)
reveals it, which is right for a known answer or a public hash and wrong for
a secret.

## Tests

`spec/sha512.feature` has FIPS 180-4's examples for both hashes and checks the
digest's shape. From the repository root:

```
self_hosting/build/v2_interp.exe packages/sha512/spec/run_spec.patlang
```
