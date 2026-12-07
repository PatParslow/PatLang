# tools

The programs that work on packages. This directory is no package itself: it
has no manifest and is never installed.

## pkg

The publisher's and the consumer's tool for package trust. Build it, then run
it from the repository root:

```
./self_hosting/build/v2.exe packages/tools/pkg.patlang packages/tools/build/pkg.exe --workers 4
./packages/tools/build/pkg.exe [--profile DIR] COMMAND ...
```

For publishing:

- `keygen NAME` makes a key and prints its public key; `public NAME` prints it
  again.
- `genesis PKGDIR NAME [NAME ...]` founds a package's group with these keys as
  its members, and prints the genesis hash, the pin consumers give.
- `propose PKGDIR` writes the release statement for the manifest's version.
  `sign PKGDIR VERSION NAME` signs it with a key, and `certify PKGDIR VERSION`
  checks that the signatures make a quorum and writes the certificate.
- `withdraw PKGDIR VERSION REASON NAME [NAME ...]` withdraws a certified
  release.

For using packages:

- `pin NAME HASH` pins a package to the genesis hash its publisher gave.
- `verify [--pins FILE] PKGDIR...` checks package directories against their
  pins, writing nothing.
- `install NAME [CONSTRAINT] --from SOURCE ...` installs a package and what it
  needs into the project's `packages/`, from package directories, zip
  archives of them, or https URLs of such archives. Further options:
  `--project DIR`, `--pins FILE`, `--pin-first-use`, `--update`, `--name NAME`
  and `--progress FILE`. `resolve` takes the same arguments and prints what
  `install` would do, changing nothing, and `list [--project DIR]` shows what
  is installed and how it stands against `trust.lock`.

While `install` or `resolve` works it answers the signals `status` and `quit`.
Keys are kept in `DIR/keys/` and pins in `DIR/pins/`, by default in the user's
own trust store. A refusal exits 1 with its reason, a usage error exits 2, and
an install stopped by `quit` exits 3. The work itself is done by the trust and
installer packages.

## verify_manifest

Checks package manifests against the files they list: each file's hash, and
that every PatLang file a package ships is listed and included. The repository
checks run it over every package.

```
./self_hosting/build/v2.exe packages/tools/verify_manifest.patlang packages/tools/build/verify_manifest.exe --workers 2
./packages/tools/build/verify_manifest.exe packages/deflate packages/zip
```

`packages/README.md` describes the manifest format, the trust records and what
`pkg` checks, in order.

## Tests

`spec/pkg.feature` runs `pkg resolve`, `install`, `list` and `verify`, and
asks a working `pkg` for its status and to quit. Publishing is covered by the
trust package's specs.
From the repository root:

```
self_hosting/build/v2_interp.exe packages/tools/spec/run_spec.patlang
```
