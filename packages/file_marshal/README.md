# file_marshal

One owner in front of the files under a root. Every change to a file goes
through the service, which applies changes one at a time, in the order they
arrive, so each file's versions have one order however many clients edit it.
Each version is kept, so any of them can be read back, undone or reverted to.
The service is reached through the port_marshal package as `files`.

An edit names the part of the file it changes by its context, the bytes before
and after it, with a position as a hint where it has one. An edit made against an older
version still lands in the right place, because the service carries its
position past the edits made since. The text_structure package edits text by
its sentences and paragraphs this way.

```patlang
include "../packages/file_marshal/service.patlang"

# a marshaller and the service, each on a thread of its own
let mport = tcp_listen(0)
let m = pm_start(mport)
let mt = thread_spawn(|mm| do
  return pm_status_line(pm_loop(mm, 2000))
end, m)
let sport = tcp_listen(0)
let s = fs_start(sport, "work", "work_history")
let st = thread_spawn(|ss, p| do
  return fs_loop(ss, p).operations
end, s, sport)
pm_register_at(mport, "files", sport)

# a client
let c = fs_connect_at(mport, "files")
let got = fs_call(c, ["read", "notes.txt"])          # count: 41 apples
let r = got[0]                                       # ["ok", 1, content]
let e = fm_with_old(fm_edit("count: ", " apples", "42"), "41")
let got = fs_call(got[1], ["edit", "notes.txt", r[1], [e], "me"])
print(got[0])                                        # [ok, 2, [[7, 2, 2]]]
let got = fs_call(got[1], ["undo", "notes.txt", 2, "me"])
let got = fs_call(got[1], ["quit", s.token])
```

## Edits (`edits.patlang`)

An edit is `[P, X, S, Z, N, W]`:

- `P`: what comes before the part to change, empty for the start of the file;
- `X`: the part as it is now, or `false` to take whatever lies between P and S;
- `S`: what comes after it, empty for straight after P;
- `Z`: what the part becomes;
- `N`: a position where P is expected to start, or -1;
- `W`: how far from N P may start, or -1 for anywhere in the file.

There must be exactly one place that matches (within W of N, when W is given).
If there is none, or more than one, the edit is refused, saying which. When X
is given and something else is there, the refusal says what. Text is edited as
its UTF-8 bytes, so text and flat binary files are one case. A format with
offsets or checksums inside it, such as zip or PNG, has to be edited at its
own level.

- `fm_edit(before, after, new)` makes an edit; each part may be a text, a list
  of byte values or a `bytes`. `fm_with_old(e, old)` adds X,
  `fm_near(e, n, w)` adds N and W, and `fm_nearest(e)` makes the edit take
  the match nearest N when one is strictly nearer than every other, for text
  that repeats so that no context near the edit is unique.
- `fm_apply(b, e)` and `fm_apply_batch(b, edits)` apply edits to bytes
  without the service. A batch applies every edit or none.
- An edit that applies gives its shift `[o, a, b]`: at offset o, a bytes were
  removed and b inserted. `fm_map_position(n, shifts)` carries a position
  past shifts, or says it fell inside a change.

## The service (`service.patlang`)

Requests and replies are values in the history's encoding, one after another
on a connection. Contents and contexts are bytes, so text and binary pass
through untouched.

| request | reply |
|---|---|
| `["read", path]` | `["ok", version, content]` |
| `["edit", path, base, edits, client]` | `["ok", version, shifts]`, or `["refused", k, reason, version now]` |
| `["write", path, if_version, content, client]` | `["ok", version]`, or `["refused", reason, version now]`; if_version -1 writes whatever the version |
| `["append", path, bytes, client]` | `["ok", version]` |
| `["shifts", path, since]` | the shifts made since a version |
| `["find", path, pattern, cursor]` | `["found", at, next cursor]`, `["end", version now]`, or `["refused", ...]` |
| `["version", path, v]` | `["ok", content]`, or `["gone", reason]` |
| `["undo", path, k, client]` | `["ok", version]`, or `["refused", reason]` |
| `["revert", path, v, client]` | the same |
| `["clear", path, keep, token]` | `["ok", records kept]` |
| `["status"]` | `["ok", files, operations]` |
| `["quit", token]` | `["ok"]`, and the service ends |

- An edit's `base` is the version it was made against. Its positions are
  carried past the shifts since then, so it starts looking where its context
  now is.
- A `find` cursor is `[version, position]`, `[-1, 0]` for the start, and is
  carried past edits made between calls.
- An undo applies the inverse of version k's edits or append as a new version,
  and is refused when a later edit has changed the same part again. An undo
  can itself be undone. A whole write is not undone, but the file can be
  reverted past it.
- Before each operation the file is checked against its history, so a change
  made by something else is recorded as a version of its own. A write that
  names the version it replaces is then refused.
- A path is relative to the root, with `/` between its parts, and no part
  empty, `.`, `..`, or holding `:` or `\`. Anything else is refused before any
  file is touched.

`fs_start(port, root, store)` makes a service for the files under root, with
its history in store, on a port already listening, and `fs_loop(s, port)`
serves until `quit`. A client connects with `fs_connect_at(mport, "files")`
and sends requests with `fs_call(c, req)`, which gives `[reply, c2]`, the
connection to use for the next request.

## History (`history.patlang`)

A file's history is a directory in the store holding an append-only log, one
record per version, and whole copies of some versions: the first, every
whole write, every outside change, and every 64th version, so reading an old
version replays at most 64 records. The program writes a copy under a name of
its own and renames it before appending its record, and appends the record
before replacing the file. A crash therefore leaves at worst a record whose
file was not yet replaced, which the next operation finishes, or a record cut
short at the end of the log, which is left out. Nothing is flushed to the disk
by the program, so the history survives the program's crash but not a power
cut (spec 1.13).

`fh_to_facts` puts a history in a logic store, saying which versions touched
which part of the file as it is now.

## Tests

`spec/edits.feature`, `history.feature`, `service.feature` and `undo.feature`.
From the repository root:

```
self_hosting/build/v2_interp.exe packages/file_marshal/spec/run_spec.patlang
```

The design is in `docs/plans/file-marshal.md`.
