# PatLang packages

A package is a versioned set of PatLang include files described by a
manifest. For now packages live in this directory of the patlang git
repository, one directory per package:

```
packages/
  README.md                this file
  tools/                   programs that work on packages (verify_manifest.patlang, pkg.patlang)
  trust.pins               the genesis hash of each package's group (shipped pins)
  .staging/                in an installation's packages/: an install in progress (pkg install)
  <name>/
    manifest.pkg           the manifest (format below)
    <name>.patlang         the package's entry include
    *.patlang              the rest of its includes
    trust/                 its group's log and its release certificates (pkg genesis, certify)
    spec/*.feature         its Gherkin features
    spec/run_spec.patlang  the runner for those features
    spec/*.py              test oracles (Python, tests only; never shipped as code)
    tools/                 programs that make or check the package (not shipped)
    build/                 scratch output of runners and benchmarks (ignored by git)
```

A program uses a package by including its entry file:

```patlang
include "../packages/deflate/deflate.patlang"
```

Include paths resolve relative to the including file, and a file included
twice runs once, so two packages may both include a third. A package that
depends on another includes it by its path as a sibling directory (zip's
`include "../deflate/deflate.patlang"`), so an installation keeps packages
side by side under one directory, as here.

Current packages:

| package | version | what it gives |
|---------|---------|---------------|
| deflate | 0.2.0   | DEFLATE (RFC 1951) inflate and deflate, the zlib wrapper (RFC 1950), Adler-32, CRC-32 |
| zip     | 0.2.0   | zip archive reader and writer (stored and deflate entries, CRC-checked) |
| sha256  | 0.1.1   | SHA-256 (FIPS 180-4) and HMAC-SHA-256 (RFC 2104) over bytes, strings and files |
| sha512  | 0.1.2   | SHA-512 and SHA-384 (FIPS 180-4) on modint words, secret to the constant-time check (spec 2.7) |
| curve25519 | 0.1.2 | X25519 (RFC 7748) and Ed25519 (RFC 8032) on modints, verifying by declared reveals (`mod_reveal`), so a program that signs and verifies passes the constant-time check; depends on sha512 |
| aead    | 0.1.0   | authenticated encryption on modints: AEAD_CHACHA20_POLY1305 (RFC 8439) and AES-128-GCM (NIST SP 800-38D), its S-box computed; sealing and opening pass the constant-time check, the tag's verdict the one declared reveal |
| tls     | 0.2.7   | a TLS 1.3 client (RFC 8446), checked against RFC 8448's trace and OpenSSL's server, and a server, checked against this client and Python's ssl, signing with ECDSA P-256 or RSA-PSS and reading its key and chain from PEM; and its cryptography on modints: SHA-256/384, HMAC and HKDF, x25519 and P-256 key shares, RSA and ECDSA checks, ECDSA P-256 (RFC 6979) and RSA-PSS signing, X.509 chains to the system's roots (`trust_roots`), and `tls_https_get` for packages; the secret paths (the key schedule, P-256, signing) pass the constant-time check; depends on aead (its record protection), sha512 and curve25519 (`docs/plans/http-tls.md`, stages 2 to 4) |
| resolve | 0.2.0   | manifest reader, version constraints, and dependency resolution through `rule_add_to`/`solve_in`, each resolution in a rule store of its own (`docs/plans/package-manager.md`, P1) |
| file_marshal | 0.1.1 | one owner for the files under a root, reached through port_marshal as `files`: edits to text and flat binaries given by their context, writes if a version, appends, a durable history with undo and revert, and the shift each edit makes so positions can be carried past it; a lazy finder (a fibre yielding each match) and, in the service, `find` with a cursor carried past edits (`docs/plans/file-marshal.md`, steps 1 to 3 of 4); depends on port_marshal |
| text_structure | 0.1.2 | the structure of a text (sections, paragraphs, sentences), for edits by address through file_marshal; so far Unicode's sentence boundaries (UAX #29, Unicode 18.0), passing all of Unicode's conformance test, from the Unicode data kept in `data/` under the Unicode licence (`docs/plans/text-structure.md`); depends on file_marshal and dom |
| installer | 0.3.0 | `pkg install` from package directories, zip archives of them, or https URLs of such archives: candidates verified against the trust store's pins, resolution, a GOAP plan that stages, verifies and installs each package after its dependencies, a commit written down first and finished after a crash, the store's epochs and `trust.lock`; `pkg resolve` (the plan, changing nothing) and `pkg list`; a tick before each piece of work, which `pkg` uses to answer `status` and stop on `quit`; depends on trust, resolve, zip and tls (`docs/plans/package-trust.md`, S5 and S6; `docs/plans/package-manager.md`, P3) |
| port_marshal | 0.1.2 | one well-known port (9400) for local services: a service on any free port registers a name, and a client asks for the name and is piped through (`docs/plans/port-marshal.md`); depends on signals |
| signals | 0.1.0 | signals between local programs: claim a port, allow the signals a peer may send, answer them with `when` handlers, each message carrying the run's token; a mailbox driver where there is no TCP (moved from `self_hosting/lib`, #286) |
| dom     | 0.1.0 | a page as a tree of nodes with a browser DOM's structure, built and queried by tag, id and class, written out as HTML (escaped once, in the writer) and read back through html_scan (moved from `self_hosting/lib`, #286) |
| trust   | 0.1.0   | trust records (view, genesis, transition, release, withdrawal) and every check of a release against its group's log, with the signature check passed in, and that check in PatLang (`trust_ed25519_verifier`, Ed25519 from curve25519), and the trust store (pins, epochs, shipped pins) and `trust.lock`; depends on sha256 and curve25519 (`docs/plans/package-trust.md`, T1, S1, S2, S3's publishing and S4's verifying against the store) |
| units   | 0.1.0   | physical quantities in SI and imperial units: a number and the exponents of SI's seven base units; `*` and `/` combine them (a number on either side, through the operators on the right, spec 1.4), `+`, `-` and the comparisons stop the program naming both dimensions when they differ, `q_expect(m * a, "N")` checks a result's unit, and conversions (`q_in`, `q_text_in`) are exact, with SI prefixes and degC/degF; not yet signed (no trust records) |

deflate and zip take their data as a `bytes` or a list of ints from 0 to 255,
and give a `bytes` (one byte of memory a byte, where a list holds sixteen):
from 0.2.0, which changed what they give; 0.1.x gave lists. On 2 MB, the
deflate benchmark's peak working set went from 301 MB to 93 MB, and is 56 MB
since the runtime commits pages 16 MB at a time (measured 2026-11-19, three
runs, no gates running).

## Manifest format (draft)

`manifest.pkg` is plain text, one field per line, `key value`. Blank lines
and lines starting with `#` are ignored. Keys may repeat where a list is
meant. Every value is ASCII, so a PatLang program can parse a manifest with
`split_lines` and one split at the first space.

```
# packages/zip/manifest.pkg
package zip
version 0.2.0
summary zip archive reader and writer (stored and deflated entries, CRC-32 checked)
entry zip.patlang
include zip.patlang
depends deflate >= 0.2.0, < 0.3.0
file zip.patlang sha256 678f05c8b19ec0ab1443cdbdee930fa4b232eeaaefd666e74b4356ac9c684005
```

| key       | count     | meaning |
|-----------|-----------|---------|
| `package` | exactly 1 | the name: lower case letters, digits and `_` |
| `version` | exactly 1 | `MAJOR.MINOR.PATCH`, compared numerically field by field |
| `summary` | 0 or 1    | one line of description |
| `entry`   | exactly 1 | the include a user program names; it includes the rest |
| `include` | 1 or more | every PatLang file the package ships, relative to its directory |
| `depends` | 0 or more | `<name> <constraint>[, <constraint>...]`; every constraint must hold |
| `file`    | 1 or more | `<path> sha256 <64 hex digits>`, one per shipped file |

A manifest is refused (by `packages/resolve`'s reader, naming the line) when:

- a key is unknown, has no value, or is a single-valued key given twice;
- the name is not lower case letters, digits and `_`, or the version is not
  three plain numbers (no leading zeros, no pre-release suffix);
- the same `include` or `file` path is given twice, an `include` has no
  `file` line, a `file` names no `include`, or the `entry` is not an
  `include`;
- a package has two `depends` lines for one dependency, depends on itself,
  gives the same constraint twice, or ends a constraint list with a comma.

A version constraint is an operator and a version: `=`, `>=`, `>`, `<=`, `<`.
`depends deflate >= 0.2.0, < 0.3.0` means any 0.2.x from 0.2.0 up. There is
no caret or tilde shorthand: a range is written out, which keeps both the
parser and the rules below to plain comparisons.

The `file` lines give the content hash of each shipped file (the bytes as
committed, SHA-256). They cover `include` files only: specs, oracles and
build output are not part of what a user program loads.
`packages/tools/verify_manifest.patlang`, built on the sha256 package,
checks them:

```
./self_hosting/build/v2.exe packages/tools/verify_manifest.patlang packages/tools/build/verify_manifest.exe --workers 2
./packages/tools/build/verify_manifest.exe packages/deflate packages/zip packages/sha256
```

It prints `ok`, `MISMATCH`, `MISSING` or `MALFORMED` for each `file` line,
`OUTSIDE` for a `file` line whose path leaves the package (a `..` part, a
leading `/` or `\`, or a `:`), which it never reads, `UNLISTED` for each
PatLang file the package ships (any outside `spec/`, `tools/` and `build/`)
that no `file` line names, `NO-INCLUDE` for a `file` line no `include` names
and `NO-FILE` for an `include` with no `file` line (both refused by
`packages/resolve`'s reader), and `NO-DEPENDS` for a sibling package an
include file includes by path (`include "../NAME/..."`) with no `depends`
line, since an installer brings only what `depends` names. It exits non-zero
on any of these, and the repository checks run it over every package. The files are committed with LF line ends
whatever the platform (`.gitattributes`: `packages/** text eol=lf`), so a
checkout's bytes are the ones hashed.

## Resolution and installation

The plan is in `docs/plans/package-manager.md`. Resolution is built
(`packages/resolve`, P1): manifests become facts, version constraints become
rules over version-order facts computed in PatLang, and the resolver chooses
the newest versions that fit, reporting a conflict with its requirers when
none do. Installation is built (`packages/installer`): a GOAP plan whose
stage, verify and install actions have each dependency's installation as a
precondition, run by `pkg install` from package directories:

```
./packages/tools/build/pkg.exe install zip --from SOURCES --project .
```

It installs into `./packages/`, records each package's version, pin and
manifest hash in `./trust.lock`, and refuses a package that does not verify
against its pin (below). A source may be a directory, a zip archive of one
(`--from packages.zip`), or an https URL of such an archive
(`--from https://example.org/packages.zip`, fetched with TLS 1.3 and the
system's roots); an archive's entry whose name would leave its directory is
refused before anything is written.

## Trust: how packages are signed, and why

### Why sign packages at all

A package is code your program will run. Before `pkg` installs one it has
to answer three questions:

1. Are these the files the package's manifest names?
2. Is this manifest one the package's publishers actually released?
3. Do those publishers still stand behind it: are they still the package's
   publishers, and has the release not been withdrawn?

The `file` lines in a manifest answer the first: each names a file and its
SHA-256 hash. They cannot answer the second, because anyone who can change
a file can also change the manifest beside it. A mirror, a compromised
download server, a tampered archive or a copy passed between machines could
all hand you a package whose files and manifest agree with each other and
were never published by anyone you trust. A signature by the publishers
over the manifest's hash closes that gap: changing any file changes its hash,
which changes the manifest, which no longer matches what was signed, and
making a new signature needs a publisher's secret key.

Signing also means **where a package came from does not matter**. A
directory, a zip archive, or an https URL are all checked the same way, so a
package fetched from an untrusted mirror is as safe as one from the
repository, provided it verifies. HTTPS protects the transfer; the
signature protects the package.

### The model in brief

PatLang's package trust uses the same group model as its networking
(`docs/plans/package-trust.md`, `docs/plans/ensemble-membership.md`):

- **A package's publishers form a group.** Each member has an Ed25519 key
  pair they made themselves. The group's **membership view** lists the
  members' public keys and its **quorum**: how many must sign for the group
  to have decided something (by default a majority; a group of one needs
  its one member).
- **The group starts at a genesis record**, signed by every founding member.
  The SHA-256 hash of that record identifies the group for good. This hash
  is what you **pin**: it is the one thing you have to get from somewhere you
  trust.
- **Membership changes are epochs.** Each change is a transition record
  signed by a quorum of the members before it, so the group's whole history
  is a chain back to the genesis. A consumer who pinned the genesis can
  follow the chain to the current members without trusting anyone new.
- **A release is a statement** naming the package, its version and its
  manifest's hash, signed by a quorum of the group at the current epoch: that
  quorum of signatures is the release's **certificate**.
- **A withdrawal** is a certified statement that a release should no longer
  be installed (a bad build, a vulnerability), with its reason.
- **Verifying uses only public data.** Every record and signature ships in the
  package's `trust/` directory, so checking needs no network, no server and
  no secret, and works years after the release with no publisher online.

No real-world identity is involved anywhere. A publisher is whoever holds a
key in the group; your pin says which group you trust.

The records are plain ASCII text, one `key value` field a line. A real
release certificate, for this repository's zip package:

```
record patlang-release 1
group 498b853f...c3a4          the genesis hash: which group
epoch 0                        which epoch of its membership
view bef616b4...d8f5           the hash of that epoch's membership view
package zip
version 0.2.0
manifest e383217c...0e8d       the hash of manifest.pkg
created 2026-11-24
```

with `0.2.0.sig` beside it holding `sign SLOT SIGNATURE`, one line for each
member who signed.

### What `pkg` checks, in order

Given a package directory (`pkg verify`, and every candidate `pkg install`
or `pkg resolve` considers):

1. every file the manifest names is there and matches its hash (an install
   copies only those files and the trust records, so anything else shipped
   in the directory is left behind);
2. the genesis record's hash is the one pinned for this package's name, and
   every founder signed it;
3. each membership transition starts from the epoch before it and is signed
   by a quorum of that epoch's members;
4. the log has not gone backwards: it reaches at least the highest epoch
   your trust store has seen for this package (a stale log replayed by a
   mirror is refused);
5. the release certificate names this package, this version and this
   manifest's hash, at an epoch in the log, signed by a quorum of that
   epoch's members;
6. no withdrawal names the release, and no signer's key was revoked by a
   later transition in a way that leaves the release short of its quorum.

If any check fails, the package is refused with the reason, and an install
changes nothing in your project.

### Where your first pin comes from

A package cannot vouch for its own genesis hash, because whoever could
change the package could change a pin shipped inside it. So the first pin
comes from outside it, in one of three ways:

- **Shipped:** `packages/trust.pins` in this repository lists the genesis
  hash of each of the repository's own packages. Give it with
  `--pins packages/trust.pins`. You are then trusting this repository's
  history for those hashes.
- **Given by you:** `pkg pin NAME HASH`, with a hash the publisher gave you
  through a channel you trust (their own site, a signed message, in person).
  A pin you gave wins over a shipped one, and a difference between them is
  reported.
- **On first use**, only when you ask (`pkg install NAME --pin-first-use`):
  the genesis hash of whatever you install first is recorded. This catches
  any substitution after that first install, and nothing before it; `pkg`
  says when it has taken a pin this way.

Pins and the highest epoch seen live in your **trust store**, one file a
package under `PatLang/trust/pins/` in your user data directory
(`LOCALAPPDATA` on Windows; `XDG_DATA_HOME`, else `~/.local/share`, on
Linux), or under `--profile DIR`. Only you should be able to write there.

Trust does not carry from a package to its dependencies: zip depending on
deflate does not make deflate trusted. Each package is checked against its
own pin, so you need one for every package an install brings in.

### The project's `trust.lock`

`pkg install` writes `trust.lock` beside the project's `packages/`: one line
a package, with the version, the pin and the manifest hash it installed.
Commit it with the project. A later install that would change any of those
for a locked package is refused unless you pass `--update`, so a checkout
builds with exactly the packages it was tested with, and a newly released
version (even a properly signed one) arrives only when you ask for it.
`pkg list` shows how each installed package stands against the lock.

### Using it: installing signed packages

```
# build pkg once, from the repository root
./self_hosting/build/v2.exe packages/tools/pkg.patlang packages/tools/build/pkg.exe --workers 4

# the repository's own packages, trusting the shipped pins
./packages/tools/build/pkg.exe install text_structure --from packages --project DIR --pins packages/trust.pins

# someone else's package: pin its group first, with the hash they gave you
./packages/tools/build/pkg.exe pin mypkg GENESIS-HASH
./packages/tools/build/pkg.exe install mypkg --from https://example.org/mypkg.zip --project DIR

# check a package directory without installing it
./packages/tools/build/pkg.exe verify --pins packages/trust.pins packages/zip
```

The first install puts text_structure and what it depends on (file_marshal,
port_marshal, signals and dom) into `DIR/packages/`, each after its own
dependencies and each verified where it was staged before anything in
`DIR/packages/` changes.

### Publishing: signing your own package

Once per publisher, make a key. It is written to `keys/NAME` in your profile
directory and its public key printed:

```
./packages/tools/build/pkg.exe keygen alice
```

Once per package, found its group with the founders' keys. Every founder
signs the genesis here, so with several founders each runs this in a
profile holding their own key, or the keys are brought together for it.
The printed genesis hash is what you publish for consumers to pin:

```
./packages/tools/build/pkg.exe genesis packages/mypkg alice
```

For each release, after the manifest's `file` lines and `version` are final:

```
./packages/tools/build/pkg.exe propose packages/mypkg                # writes trust/release/VERSION.rec
./packages/tools/build/pkg.exe sign packages/mypkg 0.1.0 alice       # each member: VERSION.sig.SLOT
./packages/tools/build/pkg.exe certify packages/mypkg 0.1.0          # a quorum of those into VERSION.sig
```

`certify` refuses until enough members have signed. Ship the package
directory with its `trust/` directory; that is everything a consumer needs.

Any change to what a package ships (a file, a dependency, the version)
changes its manifest, so it needs a new version and a new release: until
then `pkg verify` refuses it, since the manifest is no longer the one the
release names. To withdraw a release, a quorum signs:

```
./packages/tools/build/pkg.exe withdraw packages/mypkg 0.1.0 "a bad build" alice
```

**Look after your key.** `keys/NAME` holds the secret seed in plain hex, with
no passphrase: anyone who reads it can sign releases as you. Keep it in a
directory only you can read, and back it up. Losing it means you can no
longer sign for the group, and a group of one with a lost key cannot sign
another release.

### What is not built yet

- **Changing a group's membership.** Transitions (adding a member, removing
  one, revoking a key) are in the record formats and `pkg` checks them, but
  `pkg` has no command yet to make one. Until it does, a group keeps its
  founding members.
- **Recommended pins for dependencies** (a manifest suggesting a pin for a
  package it depends on) are planned, not built.
- Each of the repository's own packages has a group of one member, the
  owner's key, so their releases rest on that one key.

### `pkg resolve`, `pkg list`, and watching an install

`pkg resolve`, given what `pkg install` is given, prints what an install
would do (a line a package, `install NAME VERSION epoch N pin SOURCE` or
`installed already NAME VERSION`) and changes nothing. `pkg list [--project
DIR]` prints each installed package, its version and how it stands against
`trust.lock` (`locked`, `not in trust.lock`, or how they differ). While
`install` or `resolve` works it answers `status` (what it is doing: the
source it fetches, the package it examines, the step of its plan) and `quit`
(stop before the next of those, leaving `packages/` as it was; exit code 3),
announced as `pkg` (`--name NAME` for another) so `signal_discover_one`
finds it; `--progress FILE` also writes each of those steps to FILE as it
starts.

A package includes only its own files and its siblings' (`../NAME/...`, each
with a `depends` line), never a path that leaves `packages/`: installed in a
project, `../../` names nothing there. `verify_manifest` reports such an
include as `LEAVES` (#286). The standard libraries move into packages as
packages need them: `signals` and `dom` were the first, and their old paths
in `self_hosting/lib/` now include the package's copy.

The records' checks are in `packages/trust` (with Ed25519 written in
PatLang, in `packages/curve25519`), and
`self_hosting/v2/examples/trust_attacks.patlang` runs them against fifteen
attacks: a trojan under a genuine release, forged, duplicated, copied and
malleated signatures, a counterfeit group, a leaked key used before and
after its revocation, a log entry admitting the attacker, a replayed log,
and a forged withdrawal.

## Running a package's specs

From the repository root, build a runner with the v2 compiler and run it.
Each runner calls Python (`py -3 -I`, its `spec/oracle.py`) as the
reference implementation:

```
./self_hosting/build/v2.exe packages/deflate/spec/run_spec.patlang packages/deflate/build/run_spec.exe --workers 2
./packages/deflate/build/run_spec.exe
./self_hosting/build/v2.exe packages/zip/spec/run_spec.patlang packages/zip/build/run_spec.exe --workers 2
./packages/zip/build/run_spec.exe
./self_hosting/build/v2.exe packages/sha256/spec/run_spec.patlang packages/sha256/build/run_spec.exe --workers 2
./packages/sha256/build/run_spec.exe
```

A runner given a feature file as its argument runs that file alone.

Feature files are UTF-8, and `self_hosting/lib/gherkin.patlang` reads them
as characters, so a step's text may hold any character. The zip feature
writes its non-ASCII names as `\uXXXX` escapes, which its steps decode; it
was written when the runner read one byte per character.

`packages/deflate/spec/bench.patlang` times inflate and deflate at four
doubling sizes. Its data files go in `packages/deflate/build/`, made with
`spec/oracle.py gen KIND N OUT` and `spec/oracle.py zcompress IN OUT 6
default` for KIND text, random and repetitive and N 262144, 524288,
1048576 and 2097152, named `bench_KIND_N.bin` and `bench_KIND_N.z`.
`packages/sha256/spec/bench.patlang` times SHA-256 the same way.

A String is held as its UTF-8 bytes, and `bytes_from_str` copies them out
whole; the sha256 package's `utf8_encode` (`packages/sha256/text.patlang`)
gives them as the list of ints its functions take.
