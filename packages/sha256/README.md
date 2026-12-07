# sha256

SHA-256 (FIPS 180-4) and HMAC-SHA-256 (RFC 2104), over lists of bytes
(`List<Int>`, each 0 to 255), strings and files.

```patlang
include "../packages/sha256/sha256.patlang"

print(sha256_string_hex("abc"))
# ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad

let h = sha256_new()
sha256_update(h, utf8_encode("ab"))
sha256_update(h, utf8_encode("c"))
print(bytes_to_hex(sha256_finish(h)))     # the same digest

print(hmac_sha256_hex(utf8_encode("key"), utf8_encode("The quick brown fox jumps over the lazy dog")))
# f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8
```

## Functions

- `sha256_new()` starts a hash, which `sha256_update(h, bytes)` adds to in
  place. `sha256_finish(h)` gives the 32-byte digest; asked again, it gives
  the same digest, and an update after it gives `false` and changes nothing.
  Updates may be of any length, empty ones included.
- `sha256_bytes(bytes)` and `sha256_hex(bytes)` hash a list at once, giving
  the digest as bytes or as 64 lowercase hex digits.
- `sha256_string(text)` and `sha256_string_hex(text)` hash a string's UTF-8
  bytes.
- `sha256_file(path)` gives `["ok", digest]` or `["err", message]`, and
  reads the file 1 MB at a time, so a large file is not held whole.
  `sha256_file_hex(path)` gives the hex digest, or `""` for a file it cannot
  read.
- `hmac_sha256(key, data)` and `hmac_sha256_hex(key, data)` take byte lists.
  A key longer than the 64-byte block is hashed first, and a shorter one is
  padded with zeros.
- Helpers: `bytes_to_hex(bytes)`, `hex_to_bytes(text)`, `utf8_encode(text)`,
  and `digest_equal(a, b)`, which compares every byte of two lists whatever
  it finds, for checking a MAC.

For hashing secrets under the constant-time check (spec 2.7), the tls package
has a SHA-256 on modint words (`tls/sha256m.patlang`), and the sha512 package
does the same for SHA-512 and SHA-384.

## Tests

`spec/sha256.feature` covers FIPS 180-4's examples, one million "a", padding
at every length near a block boundary, incremental updates split at chosen
offsets, files of more and less than one read window, UTF-8 widths, and RFC
4231's HMAC cases. From the repository root:

```
self_hosting/build/v2_interp.exe packages/sha256/spec/run_spec.patlang
```

The runner checks the random data, the files and the UTF-8 cases against
Python's `hashlib` and `hmac` through `spec/oracle.py`. `spec/bench.patlang`
times the hash in memory and from files at four doubling sizes.
