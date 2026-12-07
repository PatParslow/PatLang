# zip

Reads and writes zip archives (PKWARE's APPNOTE): local file headers, the
central directory and the end-of-central-directory record. Entries are stored
(method 0) or deflated (method 8, through the deflate package), and each is
CRC-32 checked on reading. PatLang's package installer reads packages from
zip archives with it.

```patlang
include "../packages/zip/zip.patlang"

let arc = zip_build([["docs/", [], "stored"], ["docs/a.txt", bytes_from_str("hello"), "deflated"]])
write_file_bytes("out.zip", arc)

let r = zip_read(arc)        # ["ok", entries]
let e = r[1][1]
print(e[0])                  # docs/a.txt
print(bytes_to_str(e[1]))    # hello
```

## Functions

- `zip_build(entries)` gives the archive as a `bytes`. Each entry is
  `[name, data, method]`, with the method `"stored"` or `"deflated"` and the
  data a `bytes` or a list of ints from 0 to 255. A name ending in `/` is a
  directory, given no data.
- `zip_read(archive)` gives `["ok", entries]`, in the central directory's
  order and shaped as `zip_build` takes them, each entry's data a `bytes`; or
  `["err", message]`. The archive may be a `bytes` or a list.
- `zip_directory(archive)` lists the entries without reading their data:
  `["ok", records]`, each record `[name, method number, crc32, compressed
  size, size, local header offset, flags]`, or `["err", message]`.

Names are written as UTF-8, with flag bit 11 set when a name is not ASCII. A
name read without bit 11 is taken a byte to a character (as Latin-1) rather
than as code page 437. An archive comment and entries' extra fields are
skipped.

Reading reports as an error what this package does not support: ZIP64
(archives or entries of 4 GB or more, or 65,535 entries or more), encryption,
archives split over several disks, and methods other than 0 and 8. Entries
are written dated 1980-01-01 00:00, the earliest DOS date.

## Tests

`spec/zip.feature` writes archives that Python's `zipfile` reads and reads
ones it wrote, including an empty archive, UTF-8 names, a comment and extra
fields, and entries over a megabyte. It also checks that a changed byte, a
truncated archive and bytes that are no zip are reported. From the repository
root:

```
self_hosting/build/v2_interp.exe packages/zip/spec/run_spec.patlang
```

The runner reaches Python through `spec/oracle.py`.
