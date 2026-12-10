---
name: patlang-change
description: Use when taking any change to PatLang from start to commit -- a language or runtime change, a new runtime function, a library fix, a new or changed test, runner or tool. The checklist from scenario to gates to commit, with the extra steps a runtime function, a selftest, a fixture and a gates suite each need, and the checks to run before handing anything to a long gates run.
---

# patlang-change

The order a change goes in, and what each kind of change also needs. CLAUDE.md
says why; this says what to do next. Work through it in order and say in your
report which steps ran and which did not.

## 1. Before touching code

- Read the code the claim is about. A plan doc or a comment is a claim, not a
  fact (CLAUDE.md 2.6).
- Is a gates run going? (`bash self_hosting/v2/tools/gates.sh --status`.) If so,
  edit nothing it reads; a runtime file is read by the compiler unit.
- If the fix only works because "values here are always X", stop and ask the
  owner whether the language should make the distinction.

## 2. RED

- Language or runtime behaviour: a scenario in `spec_library/values_and_memory/`
  (part 1) with a fixture in `self_hosting/v2/spec/fixtures/`, its step and
  expected output in `self_hosting/v2/spec/run_values_and_memory.patlang`.
- Library behaviour: a check in that library's `*_selftest.patlang`.
- Run it and see it fail for the reason you expect:
  `self_hosting/build/v2_interp.exe FIXTURE.patlang < /dev/null`.

## 3. GREEN, on every engine it claims

- Interpreted: `self_hosting/build/v2_interp.exe F < /dev/null`.
- Compiled: `self_hosting/build/v2.exe F OUT.exe`, then `OUT.exe < /dev/null`.
- Compare the two outputs with `cmp`. Where the browser host matters, also
  `--wasm` and `node self_hosting/v2/wasm/run_node.mjs OUT.wasm`.
- A runtime change needs the interpreter rebuilt before the interpreted run means
  anything (CLAUDE.md section 1).

## 4. What each kind of change also needs

**A new or changed runtime function** (`self_hosting/v2/runtime/`):
- a contract that is true for every input, including `..` paths, empty strings
  and non-ASCII text: both a `require` and an `ensure` when it takes arguments
  (`require value_live(v)` at least), since `part2/contracts` counts them;
- a line in `docs/spec/values-and-memory.md` in the section it belongs to;
- a fixture and scenario, and the fixture's name in `st_engines_agree`'s list.
  Before naming a new fixture, list `self_hosting/v2/spec/fixtures/` for the
  stem: a near-identical name (`vi_modint_words`, `vi_modint_word_form`) is
  read as the wrong file later;
- if it calls `extern_call`, the same entry point in the WASM host
  (`self_hosting/v2/wasm/executor.mjs`), answering as the browser can;
- the interpreter rebuilt.

**A changed primitive** (`xv_prim` in `x64.patlang`, `wv_prim` in `wasm.patlang`):
- the same change in its Python twins, `bootstrap/ir_reader.py` and
  `bootstrap/ir_wasm.py`. The gates' `wasm` unit catches a stale `ir_wasm.py`;
  nothing catches a stale `ir_reader.py` unless the compiler itself meets the
  case. Check both by hand: `v2.exe F OUT.ir --ir --check-runtime`, then each
  Python tool on that IR, run, and `cmp` with the fixture's `.expected`.

**A new selftest** (`*_selftest.patlang`):
- its path in `self_hosting/tools/run_selftests.patlang`'s list, or in the
  retired list with a reason; the repository checks fail otherwise;
- scratch files under `spec_out()` (from `lib/v2_engines.patlang`), never in the
  source tree, cleared at the start: the gates give a unit the same directory
  every run, so a program that resumes from files it finds (the crawler) picks
  up the last run's state. Run a new selftest twice with one
  `PATLANG_SPEC_OUT` to check;
- programs it writes run through `lib/program_run.patlang` (`run_interpreted`,
  `run_compiled`, `printed`); a library they include is named by
  `path_absolute(...)`;
- an external tool it needs is checked with `expect(ctx, ..., has_program(NAME), true)`;
- it ends with `ctx_report(ctx)`, or prints `ALL TESTS PASSED` only when it did.

**A new runner, suite or fixture directory**: its unit and inputs in
`self_hosting/v2/tools/gates.patlang` (see the `gates` skill), and a line in
`docs/plans/gates.md`.

**A rule that a set must stay complete**: a scenario in
`spec_library/repository/repository.feature`, with its step in
`self_hosting/tools/run_repository_checks.patlang`. Prove the check works by
adding a file that breaks it, seeing it fail, and deleting the file.

## 5. Before the gates

- Edits to many files go through `py -3 -I tools/edit_files.py SPEC` (CLAUDE.md
  2.5), with `--check` first when unsure.
- Reread every loop you touched for `s = s + ...` (CLAUDE.md 4.5).
- Run the changed path by hand on a real input: a rewritten runner with one real
  argument, a changed selftest through `run_selftests.patlang PATH`.
- **Rerun every scenario whose expected text you copied from a program's
  output** after your last edit to anything that program reads, through its
  runner (one feature file, interpreted). An expectation copied at 20:51 from
  the constant-time check on RSA signing went stale at 20:54, when `keys.patlang`
  and `sign.patlang` changed: the check lists its declared reveals in the order
  it reaches them, and the gates failed it on three engines. Because 533 units
  read the step file, correcting it cost an hour of gates.
- Make a failure path fail once and read the exit code without a pipe after the
  command.
- `self_hosting/build/v2_interp.exe self_hosting/tools/run_repository_checks.patlang`
  (about a minute) catches unlisted selftests, unrun fixtures and retired-tool
  references.
- **A runtime change on a common path** (indexing, lists, cells, numbers): run
  `self_hosting/build/v2.exe self_hosting/v2/spec/fixtures/ct_curve25519.patlang --constant-time`
  (a minute). The check cannot tell a branch on a value's class from another, so
  a new branch that computes an address from a value (`value_data(v) + 40`) is
  followed as if `v` were a modint, and spreads to everything it calls: a bytes
  branch in `index_get` made it report 120 places. Mark what depends on a
  block's use, not its contents, with `ct_public`.
- **A change to a compiler analysis** (`x64.patlang`, `own.patlang`, `lower.patlang`,
  `jobs.patlang`): build `self_hosting/v2/spec/fixtures/rt_big_frame.patlang` with a trial
  compiler (about 3 minutes uncached). Its `__main` has 30,000 instructions and its
  `__register` 9,000. State kept per slot in a list searched or copied at each instruction
  (a map of temporaries, or one only a clear empties, and before ownership nothing does)
  is quadratic there: such a summary ran for over ten minutes on `__main`, found by the
  gates two hours into a run. Keep per-slot state in vectors indexed by slot.
- **A spec runner, run as the gates run it:** interpreted, one feature file at a
  time, with `PATLANG_SPEC_OUT` set to a fresh directory, from a checkout with no
  `build` directories. Scratch paths come from `spec_out()`; the package specs
  wrote to `packages/*/build/`, which only a hand run had made.
- **A check that must act inside a window another process times is a race.**
  The idle-daemon scenario had to find the daemon before its one idle second ran
  out. It passed on an idle machine and failed under the gates. Check the result
  that doesn't depend on winning (the exit code only the idle path gives).
- **An OS-layer function gets its scenario run on every target.** On Linux
  `is_alive` collected the child's status and a listener's port stayed taken
  after its program ended. Both passed on Windows, and each fixture now runs on
  `part1_linux` too: a new `os_windows`/`os_linux` behaviour gets a part 1
  fixture, not only a Windows test.
- **Read the whole transcript, not up to the program's end.** ConPTY sends a
  program's last output after the program has ended: `pty_close` gives it.

## 5.5 Measuring a change (an optimisation, or a claim about cost)

- Measure before and after at three or four sizes, and say which runs are
  comparable: a trial compiler with a different cache key rebuilds everything on
  its first run.
- **A trial must be shown to differ before it is timed.** A trial build meant to
  change generated code has `--ir` output that differs from the baseline's (`cmp`);
  print the edited function before building it. A trial that changed nothing
  times the same as the baseline, and reads as "this costs nothing".
- **A baseline for a runtime change comes from the old sources.** A compiled
  program gets the runtime from the tree the compiler sits in (the nearest
  directory above `v2.exe` holding `self_hosting/v2/runtime/`; the working
  directory's for a copy outside any tree), not from the compiler binary: two
  compilers in the edited tree build the same runtime. Put the baseline
  compiler in a checkout of the old sources (a `git worktree`'s
  `self_hosting/build/`), and check it lacks the change (grep for a new
  function's name).
- Before fixing a suspected cost, take it away in a trial and time that: a real
  quadratic can still be no part of a real workload's time.
- **A scaling check in a test counts `cpu_cycles()`, not `clock_ms()`.** The gates
  run units on every core at once, and a clock reading counts the time a unit
  waited for a processor: three checks comparing clock times failed there and
  nowhere else. The clock is for what really is about time: deadlines, sleeps,
  threads working together.
- **A scaling check leaves room on both sides.** `cpu_cycles` still moves by a
  third from one run to the next (the processor's speed, a busy core sibling).
  Compare sizes four times apart against a bound of eight: linear work gives
  four, quadratic sixteen, and eight is a factor of two from each. Twice the
  size against a bound of three leaves a factor of 1.5, and 2.5 times against
  three left 1.2, which failed. Time the two sizes in turn and keep the
  cheapest of each.

## 6. Gates, docs, commit

- `bash self_hosting/v2/tools/gates.sh` in the background with a long timeout;
  wait for it rather than polling.
- Docs and spec in the same commit as the code. Report what ran: the command,
  the counts, and anything not run.
- Commit only when asked, staged explicitly, with the Co-Authored-By line; push
  only when asked. New issues go on board 5.
- Write the message from `git diff --cached --stat`, not from memory of the
  session: a bullet once claimed a change an earlier commit had already made.
- **Time only on an idle machine.** Before a fine-grained timing, check the load
  (`Get-CimInstance Win32_Processor` LoadPercentage). At 37% load, splitting a
  path gave readings where removing code made it slower.
