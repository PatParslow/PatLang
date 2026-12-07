# deflate

DEFLATE (RFC 1951) compression and decompression, the zlib wrapper (RFC
1950), and the Adler-32 and CRC-32 checksums. The zip package and PatLang's
package installer build on it.

```patlang
include "../packages/deflate/deflate.patlang"

let data = [97, 98, 99, 97, 98, 99, 97, 98, 99]
let z = zlib_compress(data, "dynamic")     # a bytes
let back = zlib_decompress(z)              # ["ok", bytes]
print(bytes_to_list(back[1]) == data)      # true
print(crc32_bytes(data))
```

Input may be a `bytes` (spec 1.5) or a list of ints from 0 to 255. Output is
a `bytes`; `bytes_to_list` turns it into a list.

## Functions

- `deflate_raw(bytes, mode)` writes a raw DEFLATE stream, and
  `zlib_compress(bytes, mode)` the same in the zlib wrapper. The mode is:
  - `"stored"`: stored blocks only, with no compression;
  - `"fixed"`: LZ77 matching and fixed-Huffman blocks;
  - `"dynamic"`: LZ77 matching, each block written as whichever of dynamic
    Huffman, fixed Huffman or stored is smallest for it.

  LZ77 uses a 32 KB window, 3-byte hash chains followed at most 32 links,
  and greedy matching.
- `inflate_raw(bytes, start)` reads a raw stream starting at `bytes[start]`,
  giving `["ok", bytes, end]` with `end` the position after the stream, or
  `["err", message, at]`.
- `zlib_decompress(bytes)` gives `["ok", bytes]` or `["err", message]`, and
  checks the header and the Adler-32.
- `crc32_bytes(bytes)` and `adler32_bytes(bytes)` give a checksum at once.
  `crc32_update(crc, table, bytes, lo, hi)` with `crc32_table()`, and
  `adler32_update(adler, bytes, lo, hi)`, add a range to a running one.
- `pkg_read_bytes(path)` reads a file's bytes. The runtime's
  `write_file_bytes(path, bytes)` writes them.

## Tests

`spec/deflate.feature` checks the checksums against their standard check
string and Python's `zlib`. It runs streams in every block type both ways
between PatLang and Python, and inputs empty, of one byte, repetitive,
random, textual and over a megabyte in each mode. It also checks that a
changed checksum, a truncated stream, block type 3 and a bad header are
reported. From the repository root:

```
self_hosting/build/v2_interp.exe packages/deflate/spec/run_spec.patlang
```

The runner reaches Python's `zlib` through `spec/oracle.py`, and
`spec/bench.patlang` times compression and decompression at several sizes.
