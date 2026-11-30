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
| curve25519 | 0.1.1 | X25519 (RFC 7748) and Ed25519 (RFC 8032) on modints, verifying by declared reveals (`mod_reveal`), so a program that signs and verifies passes the constant-time check; depends on sha512 |
| tls     | 0.2.2   | a TLS 1.3 client (RFC 8446), checked against RFC 8448's trace and OpenSSL's server, and its cryptography on modints: ChaCha20-Poly1305 and AES-128-GCM, SHA-256/384, HMAC and HKDF, x25519 and P-256 key shares, RSA and ECDSA checks, X.509 chains to the system's roots (`trust_roots`), and `tls_https_get` for packages; the secret paths (the AEADs, the key schedule, P-256) pass the constant-time check; depends on sha512 and curve25519 (`docs/plans/http-tls.md`, stages 2 to 4) |
| resolve | 0.2.0   | manifest reader, version constraints, and dependency resolution through `rule_add_to`/`solve_in`, each resolution in a rule store of its own (`docs/plans/package-manager.md`, P1) |
| file_marshal | 0.1.1 | one owner for the files under a root, reached through port_marshal as `files`: edits to text and flat binaries given by their context, writes if a version, appends, a durable history with undo and revert, and the shift each edit makes so positions can be carried past it; a lazy finder (a fibre yielding each match) and, in the service, `find` with a cursor carried past edits (`docs/plans/file-marshal.md`, steps 1 to 3 of 4); depends on port_marshal |
| text_structure | 0.1.1 | the structure of a text (sections, paragraphs, sentences), for edits by address through file_marshal; so far Unicode's sentence boundaries (UAX #29, Unicode 18.0), passing all of Unicode's conformance test, from the Unicode data kept in `data/` under the Unicode licence (`docs/plans/text-structure.md`); depends on file_marshal |
| installer | 0.3.0 | `pkg install` from package directories, zip archives of them, or https URLs of such archives: candidates verified against the trust store's pins, resolution, a GOAP plan that stages, verifies and installs each package after its dependencies, a commit written down first and finished after a crash, the store's epochs and `trust.lock`; `pkg resolve` (the plan, changing nothing) and `pkg list`; a tick before each piece of work, which `pkg` uses to answer `status` and stop on `quit`; depends on trust, resolve, zip and tls (`docs/plans/package-trust.md`, S5 and S6; `docs/plans/package-manager.md`, P3) |
| port_marshal | 0.1.1 | one well-known port (9400) for local services: a service on any free port registers a name, and a client asks for the name and is piped through (`docs/plans/port-marshal.md`) |
| trust   | 0.1.0   | trust records (view, genesis, transition, release, withdrawal) and every check of a release against its group's log, with the signature check passed in, and that check in PatLang (`trust_ed25519_verifier`, Ed25519 from curve25519), and the trust store (pins, epochs, shipped pins) and `trust.lock`; depends on sha256 and curve25519 (`docs/plans/package-trust.md`, T1, S1, S2, S3's publishing and S4's verifying against the store) |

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

## Trust

Package trust uses the same group model as PatLang networking. The plan is
in `docs/plans/package-trust.md`. In outline:

- a package's publishers form a group, and a release is the group's quorum
  certificate over a statement naming the manifest's hash;
- the group's membership history is a signed log starting at a genesis
  record, whose hash a consumer pins once;
- verification uses public data only, and trust does not carry from a
  package to its dependencies.

The records and their checks are built (`packages/trust`, T1), and
`self_hosting/v2/examples/trust_attacks.patlang` runs them with Ed25519
written in PatLang. The consumer's trust store (pins, epochs that only rise,
shipped pins and `trust.lock`) is built, and so is `pkg`, the publisher's
and the consumer's tool:

```
./self_hosting/build/v2.exe packages/tools/pkg.patlang packages/tools/build/pkg.exe --workers 4
./packages/tools/build/pkg.exe keygen owner
./packages/tools/build/pkg.exe genesis packages/zip owner
./packages/tools/build/pkg.exe propose packages/zip
./packages/tools/build/pkg.exe sign packages/zip 0.2.0 owner
./packages/tools/build/pkg.exe certify packages/zip 0.2.0
./packages/tools/build/pkg.exe pin zip GENESIS-HASH
./packages/tools/build/pkg.exe verify packages/zip
```

`pkg verify` checks a package directory against the pin for its name (the
store's, else one from `--pins FILE`, lines of `pin NAME HASH`), runs every
check of the package and its log, and refuses a log behind the epoch the
store has seen. Keys and pins are kept in the user's own directory
(`--profile DIR` for another). `pkg install` runs the same checks on every
package it considers, and `pkg withdraw PKGDIR VERSION REASON NAME...` lets a
group withdraw a release.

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

Each of the repository's own packages has a group of one member, the
owner's key, with a genesis in its `trust/log/` and a release certificate
for its version in `trust/release/`, and `packages/trust.pins` lists their
genesis hashes. So a project can install them from a checkout:

```
./packages/tools/build/pkg.exe install text_structure --from packages --project DIR --pins packages/trust.pins
```

which installs port_marshal, file_marshal and text_structure, in that
order. A change to a package's manifest (any file it ships, a dependency, its
version) needs a new version and its release, made with the owner's key,
which only the owner holds: `pkg propose packages/NAME`, `pkg sign
packages/NAME VERSION owner`, `pkg certify packages/NAME VERSION`. Until
then `pkg verify` refuses the package, since its manifest is not the one the
release names.

Two packages include libraries of the repository outside `packages/`
(port_marshal `self_hosting/lib/signals.patlang`, text_structure
`self_hosting/lib/dom.patlang`), so they work installed only where that
directory is found beside the project's `packages/`.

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
