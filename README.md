# PatLang

PatLang is a programming language written in itself. Its compiler, v2, and its
interpreter are PatLang programs, and so is the runtime they share. The compiler
turns a program into a Windows x64 executable, with its own assembler and
linker, or into a WebAssembly module for the browser.

PatLang is an experiment in covering the major paradigms of programming in one
language: imperative and functional code, objects with inheritance and traits,
events, logic programming with backward chaining, goal-oriented planning,
design by contract, threads and fibres. It is also an experiment in building a
language without writing any of its code, or its formal specifications, by
hand. The project owner designed the concept and directs the work, and AI
agents wrote the code and the documentation. Every claimed result is checked by
running it, since several results in the project's history looked correct and
turned out to be wrong.

## Requirements

- Windows or Linux, on x64.
- Git.
- To build the tools rather than download them: Python 3 on Windows; Python 3
  and Node.js on Linux.
- Optional: Node.js, to run WebAssembly builds outside a browser.

## Installing

`install.ps1` (Windows) and `install.sh` (Linux and WSL) clone a release's tag
and get the compiler and the interpreter for it. Download the script and read it
first:

```bash
powershell -ExecutionPolicy Bypass -File install.ps1 [-Path]   # Windows
sh install.sh [--path]                                          # Linux
```

With no version given, they install the newest release. A clone's own script
takes over when it differs from the one you ran, so each release installs
with its own script. The tools come from one of these routes:

- **download**: the release's binaries, each checked against its
  `SHA256SUMS`;
- **compile**: built from the clone, starting from the compiler's IR, which
  takes 10 to 20 minutes;
- **check**: both, and the downloaded binaries must be byte for byte the ones
  the tagged source builds;
- **auto**: download when the release has binaries, otherwise compile. This is
  the default.

Releases from v2.2.0 on carry binaries for Windows and Linux on x64 on GitHub.
The university GitLab's copy of the project is internal: to clone or download
from it (`-Remote csgitlab`, `--remote csgitlab`), you need to sign in there.

`-Path`/`--path` puts a `patlang` command on your PATH:
`patlang run FILE [ARGS]` interprets a program, and
`patlang build FILE OUT [FLAGS]` compiles one. Each script's header lists its
options. The gates run both scripts on a local release (`install_windows`,
`install_linux`, `tools/test_install.sh`).

A release's binaries are attached by `bash tools/release.sh TAG`, run on
Windows with the tag checked out and pushed to both remotes. It attaches
nothing unless every check passes: the tracked files are the tag's, the gates
have nothing left to run, and the gated compiler rebuilds all four tools,
itself included, to the bytes it would attach. `--dry-run` runs the checks and
writes the files and `SHA256SUMS` to `self_hosting/build/release/TAG`. Windows
Defender has once flagged a compiler build as malware (a false positive from
its machine-learning model), so submit `v2.exe` to Microsoft's analysis before
announcing a release.

## Quick start

From the repository root, without the install script:

```bash
py -3 bootstrap/ir_reader.py bootstrap/v2_compiler.ir self_hosting/build/v2.exe
self_hosting/build/v2.exe self_hosting/v2/interp.patlang self_hosting/build/v2_interp.exe --workers 4
```

This builds the compiler, then the interpreter. `hello.patlang`:

```patlang
let name = "world"
print("hello, " + name)
```

```bash
self_hosting/build/v2_interp.exe hello.patlang           # interpret
self_hosting/build/v2.exe hello.patlang hello.exe        # compile
self_hosting/build/v2.exe hello.patlang hello.wasm --wasm
node self_hosting/v2/wasm/run_node.mjs hello.wasm
```

`v2.exe` finds the runtime in the tree it sits in, so it works from any directory.
[`TUTORIAL.md`](TUTORIAL.md) walks through the language.

## What it has

- **The compiler** (`self_hosting/v2/`): lowering to an IR, reference counting
  inserted by an ownership stage, x64 code generation, assembly and linking,
  each function's build cached by a hash of its inputs and run on parallel
  workers. It compiles itself, and two generations are byte identical.
- **The interpreter** (`self_hosting/v2/interpreter.patlang`): the compiler's
  own front end and runtime, walking the IR, so a program prints the same
  interpreted and compiled.
- **A bootstrap from the IR**: `bootstrap/ir_reader.py`, under 1,000 lines
  of Python, builds the compiler from `bootstrap/v2_compiler.ir`. The IR is
  specified (`docs/spec/ir.md`), so a reader in another language is a
  self-contained job.
- **WebAssembly with threads and fibres**: the host in `self_hosting/v2/wasm/`
  runs a module in a browser or Node, each thread and fibre a Worker over one
  shared memory.
- **Exact numbers**: ints overflow to bigints, dividing ints gives a rational
  when the result is not whole, and there are floats, complex numbers,
  intervals, and integers modulo n with a check that code using them takes
  the same time whatever the secret values (`self_hosting/v2/examples/`).
- **Logic and planning**: rules solved by backward chaining, in stores a
  program can make and name; a planner that finds the cheapest sequence of
  actions to a goal; `goal`, `pursue` and `activate` to run a plan.
- **Objects and events**: classes with fields, methods, single inheritance and
  traits; operators as methods; `when`/`emit` handlers; methods that declare the
  events they raise.
- **Concurrency**: OS threads, `parallel_map`, fibres, and worlds, each an
  object holding a program's state, in which another program's text can run.
- **Contracts, files, processes, TCP, signals and a message queue**: enough for
  programs that run as several processes and report their progress.
- **Packages** (`packages/`): deflate, zip, SHA-256 and SHA-512, X25519 and
  Ed25519, authenticated encryption (ChaCha20-Poly1305 and AES-GCM), a TLS 1.3
  client, package resolution and trust, each with its own features.
- **A portfolio** (`portfolio/`): example programs run in the browser, with a
  playground, a REPL, and an IDE with a debugger.

## Tests

The specification is in Gherkin (`spec_library/`), and every scenario is
executable. `self_hosting/v2/tools/gates.sh` runs them on both engines, with the
compiler's self-build, the bootstrap and the WebAssembly writers:

```bash
bash self_hosting/v2/tools/gates.sh           # what has changed since it last passed
bash self_hosting/v2/tools/gates.sh --plan    # say what would run
bash self_hosting/v2/tools/gates.sh --all     # everything
```

The gates run only what a change could affect, in parallel, leaving two cores
and 4 GB of memory free. A full run from a fresh clone takes between two and
three hours on a 20-core machine (`docs/plans/gates.md`).

## What it doesn't do

- **No sandbox.** A program can run processes, read and write any file the user
  can, and open TCP connections. Run only programs you trust.
- **Native builds are x64 only**, for Windows and (with `--linux`) Linux. Other
  systems can run the WebAssembly builds.
A file written survives the program's crash; `file_sync(path)` puts it on the
disk, so that it survives a power cut too (spec 1.13). `random_bytes(n)` gives bytes from the system's random source, fit for keys.
TCP stays on the machine unless a program declares otherwise:
`tcp_allow_remote()` lets it connect out to other machines, and
`tcp_allow_incoming()` lets a listener made with `tcp_listen_incoming(port)`
take connections from them (spec 1.8).

## Layout

```
bootstrap/            the IR reader and WebAssembly writer in Python, and the compiler's IR
docs/spec/            the specifications: values and memory, the IR
docs/plans/           design and progress notes
docs/guides/          closures, threads, fibres and worlds; passing parameters
self_hosting/v2/      the compiler, the interpreter, the runtime and the WASM host
self_hosting/lib/     libraries: lexer and parser, assembler and linker, signals, Gherkin, ...
self_hosting/tools/   the suite runners, the portfolio and site builders
spec_library/         the Gherkin features
packages/             packages, each with a manifest and features
portfolio/            the browser portfolio
friendly_cli/         synthesis and curriculum experiments, GOAP demos, a terminal
rust-runtime/         the earlier implementation in Rust; nothing above needs it
```

The repository also holds the earlier compiler (`patc1`, the block-model
backend and their libraries in `self_hosting/`), which some suites still test.
