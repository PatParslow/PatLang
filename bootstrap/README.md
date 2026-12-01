# Bootstrapping v2 from its IR (GitHub #247)

`ir_reader.py` builds a Windows x64 executable from v2's IR
(`docs/spec/ir.md`), using only Python's standard library.
`v2_compiler.ir` is the compiler's own IR, so a machine with Python and
nothing of PatLang's builds the compiler with:

```
py -3 bootstrap/ir_reader.py bootstrap/v2_compiler.ir self_hosting/build/v2.exe
```

`self_hosting/v2/tools/gates.sh` does this when there is no `v2.exe`. Whenever
the compiler's sources or the reader change, the gates also rewrite
`v2_compiler.ir` with `v2.exe ... --ir`, build a compiler from it with the
reader, and check that this compiler builds the compiler byte for byte as
`v2.exe` does.

`ir_wasm.py` builds a WebAssembly module from the same IR (GitHub #248), byte
for byte what `v2.exe SRC OUT.wasm --wasm` writes. The module runs under the
host in `self_hosting/v2/wasm/`, in a browser or in Node. The gates check
that the two writers give the same bytes for the compiler's own module.

## From a fresh clone, on Windows and on Linux

Both routes end at the gated compiler's bytes (checked 2026-12-01, GitHub #287,
from a clone at another path):

- **Windows:** the reader's compiler builds the compiler, which builds it again;
  both are byte-identical to the gated `self_hosting/build/v2.exe`, with the same
  `.key`, and the compiler so built builds `v2_interp.exe` as the gates do.
- **Linux**, with Python 3 and Node and no Windows: `ir_wasm.py` makes the compiler
  as WebAssembly, which builds the compiler for Linux under Node:

  ```
  python3 -I bootstrap/ir_wasm.py bootstrap/v2_compiler.ir self_hosting/build/v2.wasm
  node self_hosting/v2/wasm/run_node.mjs --real-files self_hosting/build/v2.wasm \
      self_hosting/v2/compile.patlang self_hosting/build/v2 --linux
  chmod +x self_hosting/build/v2
  ```

  That compiler, its rebuild of itself, and `v2.exe ... --linux` on Windows are the
  same bytes, and so are the interpreters they build. The `chmod` is for this first
  compiler alone: the WebAssembly host has no execute bit to set, and a compiler
  running on Linux sets it on what it writes (`file_make_executable`).

The reader takes the IR of a program compiled for it; `docs/spec/ir.md` gives the
form. A reader in another language needs only what that document gives.
