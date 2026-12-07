# installer

Installs packages into a project's `packages/` directory, with everything they
depend on, from package directories, zip archives of them, or https URLs of
such archives. Every candidate is verified against its pin before anything is
installed, and an install that stops part way, or crashes, leaves `packages/`
as it was, or is finished by the next run. `pkg install`, `pkg resolve` and
`pkg list` (`packages/tools/pkg.patlang`) are built on it.

```
./self_hosting/build/v2.exe packages/tools/pkg.patlang packages/tools/build/pkg.exe --workers 4
./packages/tools/build/pkg.exe install zip --from SOURCES --project .
./packages/tools/build/pkg.exe resolve zip ">= 0.2.0, < 0.3.0" --from SOURCES
./packages/tools/build/pkg.exe list --project .
```

`packages/README.md` explains packages, pins, release certificates and what
is checked before a package is installed.

## Functions

- `in_install(project, st, shipped, name, cons, sources, opts)` installs
  `name`, under the constraint `cons` (`"any"`, or resolve's form,
  `">= 0.2.0, < 0.3.0"`), into `project/packages`. `st` is the trust store
  (`trust_store_open`), and `shipped` the pins a project ships
  (`trust_read_pins`). `opts` is `[first_use, update, crash, roots, tick]`
  (the last two may be left off):
  - `first_use`: take an unpinned package's genesis hash as its pin;
  - `update`: allow the versions in `trust.lock` to change;
  - `crash`: for tests, the step after which to stop as a crash would, or
    `""`;
  - `roots`: the roots an https source's certificate is checked against, `[]`
    for the system's;
  - `tick`: a closure called with what the installer is about to do before
    each piece of work, or `false`. When it gives `false` the install stops
    there and leaves `packages/` as it was.

  It gives `["ok", [[package, version, pin source, epoch], ...]]` in the
  order installed, `["refused", [[package, version, stage, code, detail],
  ...]]`, `["stopped", what]` or `["crashed", step]`.
- `in_resolve(...)`, with the same arguments, gives the plan an install would
  carry out and changes nothing.
- `in_list(project)` gives each installed package with how it stands against
  `trust.lock`: `"locked"`, `"not in trust.lock"`, or how they differ.
- `in_recover(project, st)` finishes an install whose commit was written, or
  clears one that stopped before it.

## How an install goes

1. Each package directory in the sources is a candidate when it verifies
   against its pin: the store's pin, else a shipped one, else, with
   `first_use`, its own genesis hash. Its files, its group's log, the epoch the
   store has seen, its release certificate and the absence of a withdrawal
   are all checked. A package that fails is no candidate, and the refusal says
   why. An archive is unpacked under `packages/.sources/`, each entry's name
   first checked to stay there, and removed afterwards.
2. The resolve package chooses among the candidates.
3. `trust.lock` refuses a change to a locked version, pin or manifest unless
   `update` is given.
4. A GOAP plan stages, verifies and installs each chosen package not yet
   installed, each after its dependencies. Staging copies a package into
   `packages/.staging/NAME-VERSION`, and verifying checks that copy again.
5. Once every package has verified, the list of what to install is written
   to `packages/.staging/commit`. Then each staged directory is renamed into
   `packages/NAME`, the store's pins and epochs are recorded, `trust.lock` is
   rewritten and the staging directory is removed. A run that finds a commit
   list finishes it, and one that finds staging without one removes it.

While `pkg install` or `pkg resolve` works, it answers the signals `status`
and `quit`, announced as `pkg`, through the tick.

## Tests

`spec/install.feature` and `spec/sources.feature`: dependencies installed
first, a tampered copy or a withdrawn version refused, pins taken on first use
only when asked, a crash at any step put right, the lock file holding a
project to its versions, and zip archives and https URLs installing as
directories do. From the repository root:

```
self_hosting/build/v2_interp.exe packages/installer/spec/run_spec.patlang
```

The design is in `docs/plans/package-trust.md` (phases S5 and S6) and
`docs/plans/package-manager.md`.
