# aead

Authenticated encryption: AEAD_CHACHA20_POLY1305 (RFC 8439) and AES-128-GCM
(NIST SP 800-38D). Sealing encrypts a text and adds a 16-byte tag over it and
over additional data that stays in the clear; opening checks the tag and gives
the text back only when nothing was changed. They are written on modints
(spec 1.14), so the constant-time check (spec 2.7) follows the key and the
text as secret, and both pass it: no branch or address depends on them, and
the tag's verdict is the one value revealed.

The tls package uses them for its records.

```patlang
include "../packages/aead/aead.patlang"

let key = random_bytes(32)      # kept apart from what it seals
let nonce = random_bytes(12)    # never used twice with one key
let record = bytes_to_list(bytes_from_str("alice@example.org, 1 June 1990"))
let sealed = chacha20_poly1305_seal(key, nonce, [], record)
# store the nonce and the sealed bytes; destroying the key erases the record
let opened = chacha20_poly1305_open(key, nonce, [], sealed)
if type_of(opened) == "list" then
  # the record's bytes, as modints modulo 256
else
  print("refused")              # the wrong key, or a changed byte
end
```

## Sealing and opening

Keys, nonces, additional data and texts are lists of bytes, each an int or a
modint modulo 256. What comes out is modints modulo 256: `mod_reveal(b)`
gives a byte as an int, for writing to a file, and the constant-time check
lists each such reveal as declared.

- `chacha20_poly1305_seal(key, nonce, aad, plaintext)`: a 32-byte key and a
  12-byte nonce; gives the ciphertext followed by the 16-byte tag.
- `chacha20_poly1305_open(key, nonce, aad, sealed)`: the plaintext, or
  `false` when the tag is wrong or `sealed` is shorter than a tag.
- `chacha20_poly1305_check(key, nonce, aad, sealed)`: whether the tag is
  right, a public bool.
- `aes128_gcm_seal`, `aes128_gcm_open` and `aes128_gcm_check`: the same, with
  a 16-byte key.

The parts are usable on their own: `chacha20_xor(key, counter, nonce, data)`
and `chacha20_block`, `poly1305_mac(key, msg)` (a one-time key: never two
messages under one), and `aes128_key_schedule(key)` and
`aes128_encrypt(expanded, block)`.

## Nonces and keys

- A nonce must never be used twice with one key: two texts sealed under the
  same key and nonce give away their XOR, and let anyone make tags. A random
  12-byte nonce (`random_bytes(12)`) is safe for up to 2^32 messages under
  one key, the limit NIST SP 800-38D (section 8.3) sets for GCM with random
  nonces; a counter kept with the key is safe for as many as it can count.
- `random_bytes` gives keys from the system's random source. Its bytes are
  ints, which the constant-time check takes as public; to have the check
  follow a key through a program, make each byte a modint,
  `mod_make(b, 256)`.
- Crypto-shredding (erasing data by destroying its key) works when the key is
  kept apart from the sealed data, one key for each thing to be erasable on
  its own, and the key's every copy is gone. A file overwritten may still be
  on the disk; `file_sync` (spec 1.13) puts a write on the disk, but says
  nothing about the blocks a file used before.

There is no AES-192 or AES-256, no streaming (a text is sealed whole), and no
key derivation: HKDF is in the tls package (`kdf.patlang`). Being PatLang on
modints, it is slow next to a native library: compiled, about 26 KB a second
for ChaCha20-Poly1305 and 33 KB for AES-128-GCM, linear in the text's length.
That suits keys and records, not bulk data.

## Tests

`spec/chacha20_poly1305.feature` checks RFC 8439's known answers (sections
2.4.2, 2.5.2 and 2.8.2), and `spec/aes_gcm.feature` FIPS-197's example block
and the GCM specification's test cases 1 to 4; in both, Python's cryptography
(`spec/oracle.py`) is the reference for random keys, nonces and lengths at the
block edges, and a sealed text with a byte changed is refused. From
the repository root:

```
self_hosting/build/v2_interp.exe packages/aead/spec/run_spec.patlang
```

The constant-time check runs over sealing and opening as the `ct_aead` and
`ct_aes_gcm` fixtures of the values-and-memory suite
(`spec_library/values_and_memory/constant_time.feature`).
