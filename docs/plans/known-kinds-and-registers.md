# Known ints from contracts and calls, then in registers (#285)

Status: reviewed and agreed 2026-12-04, nothing built yet. Measured 2026-12-03, compiled,
`cpu_cycles`, the cheapest of five or more readings; the readings marked (b)
were taken while the gates ran and are a little high.

## What the remaining cost is made of

The bounded items of #285 are done: inline reads and vec writes, bigint
literals made once, the 2^63 and 2^64 moduli, bigint ordering and equality,
the regex VM. What is left is spread thinly over every runtime helper.

| what | cycles |
|---|---|
| a loop round adding to a variable | 7 |
| a call of `k0()`, no arguments, returning a constant (b) | 6 over the loop |
| a call with three int arguments and a `require` on them (b) | 33 over the loop |
| `rt_batch_high()`, a constant (b) | 5 over the loop |
| `rt_class_index(48)`: one `require`, a compare, a shift, a subtract (b) | 30 |
| `rt_size_class(16)` (b) | 36 |
| `rt_alloc(32)` + `rt_free` (b) | 360 to 410 |
| `vec_new()` made / dropped | 880 / 1,990 |
| of which registering with the cycle collector, both together | about 820 |
| `mod_make(i, 2^62)` | 1,920 |

A call itself is cheap. The cost is in the bodies: a helper whose logic is
three instructions costs 30 to 40 cycles, and `rt_alloc` with `rt_free` calls
eight of them and does a dozen operations of its own. Each operation there
takes the generic path, because the compiler knows a slot holds an int only
when every write to it gives one (spec 2.2 rule 5), and two kinds of write
never do:

1. **A parameter** is any value. `rt_class_index(size)` begins
   `require (size >= 24) and (word_and(size, 7) == 0)`: both comparisons test
   `size`'s type word and keep a fallback call, and so does every later use.
2. **A call's result** is any value. In `rt_alloc`, `ctx = rt_context()`,
   `idx = rt_class_index(size)` and `size = rt_size_class(payload)` are all
   unknown, so `ctx + 16 + 8 * idx` is three generic operations with overflow
   tests and fallback calls.

## Measured before building step 1 (2026-12-04)

Taking the kind of a parameter as known gains less than the cost table
suggests, for three reasons:

- **`+`, `-` and `*` never give a known int.** Each can overflow into a
  bigint, so its result has kind 16 even when both operands are known ints
  (`xv_write_kind`: only comparisons and bitwise operators are
  machine-only). A loop of eight arithmetic operations on a parameter costs
  the same, 22.7 cycles a round, whether the parameter is unknown or a known
  int made by `word_or(k, 0)`. The gain is in comparisons alone: five
  comparisons of two parameters cost 16.1 cycles a round unknown and 11.4
  known.
- **A loop counter is never a known int.** `let i = i + 1` gives kind 16, so
  every `i < n` in every loop takes the generic path, whatever is known
  about `n`.
- **`==` on two bools is never machine-only.** `xv_wanted_kind` wants an int
  for every operator but `not`, so comparing two known bools calls `op_eq`,
  about 30 cycles a comparison.

Two smaller findings:
- `xv_assigned_operands` gives no flow bit to a parameter, so an operation
  reading a parameter outside the block that last wrote it is never known.
- The failure branch of a `require` rejoins the normal path in the IR (`jump`
  after `rt_contract_failed`). The analysis would have to know that this call
  never returns.

Most of a helper's cost is the shape of the generated code. Every value goes
through two memory words, every temporary is cleared with two instructions
after use, and constants are stored to a slot before an operation reads
them. `rt_class_index` is 2,064 lines of assembly, and its fast path runs
about 120 instructions, most of them loads and stores.

## Revised plan (agreed 2026-12-04): contracts and ranges

The owner's answer to the measurements: kinds and ranges come from
contracts, ensures included, and from ranges. This replaces steps 1 and 2
below; step 3 (registers) follows once enough slots are known ints.

0. **Two bools compared** with `==` or `!=` are machine-only when both are
   known bools. Done 2026-12-04: a loop comparing two bools each round went
   from 55 to 15 cycles a round. The runtime's own paths gained nothing
   measurable (making and dropping a vec stays about 3,040 cycles, `[i, 2]`
   about 1,170). Each parameter now has its flow bit.
1. **Facts from contracts.** A conjunct of a `require` gives facts about a
   parameter on every path after the check: `value_class(p) == 2`, and
   bounds such as `p >= c`, `p < c`, `p <= q`. An `ensure` gives the same
   facts about a function's result at each call of it, found by name as in
   step 2 below. The compiler tries to prove each clause from the function's
   body, using its requires and its callees' ensures. A proven clause needs
   no check. A clause it cannot prove stays checked at the `return` in every
   build, as a cast, and the compiler warns that it is checked at run time,
   so the author can tighten a `require` or the code. Every ensure a caller
   relies on is therefore either proven or checked, and nothing unproven goes
   unchecked (owner, 2026-12-04). `ensure value_class(r) == 2` stays the way
   to say "an int, never a bigint".

   The require half was done 2026-12-04 (`xv_class_facts`). A failed clause
   now ends its path with `return` in the IR, since it never goes on. The
   constant-time check's `ct_stops` became a greatest fixed point, so the
   call cycle rt_stop, rt_contract_failed, rt_stop still counts as stopping.
   Five comparisons of two required-int parameters went from 18.6 to 13.7
   cycles a round, the same as for known ints. The allocator and the vec
   and list costs did not change: their arithmetic waits on ranges.

   The ensure half was done 2026-12-04. The class facts follow any slot a
   `value_class` tests, and the slots a function returns. A function each
   of whose returns comes after `value_class(r) == 2` has an int result
   (`xv_result_int`, in its summary, so its callers' cache keys change
   with it). A call of it gives a known int once its unwinding test lets
   it go on. An ensure's `value_class(X) == 2` conjuncts are checked in
   every build, the runtime's included. A check the compiler can prove is
   a jump. One it cannot prove stays checked and warns, the runtime's only
   with `--check-runtime`. A small program reaches 86 such clauses in the
   runtime: 26 proven, 60 checked, in 42 functions. The summaries take
   about 5 s of the compiler's own build on one core, spread over the
   workers. `[i, 2]` made and dropped went from about 1,190 to 1,130
   cycles; a vec and the parameter comparisons did not change. Ranges
   (step 2) should prove most of the 60, since their arithmetic is what
   leaves them unproven.
2. **Ranges.** Each slot known to be an int carries an interval, from
   constants, contracts, `list_len` and similar functions (whose ensures
   bound them), and loop tests (`while i < n`). An overflow test is dropped
   from `+`, `-` or `*` when the result's interval fits in an int. The result
   is then a known int, so `let i = i + 1` under `i < n` keeps `i` known when
   `n` is a known int.

   Done 2026-12-05 (`ranges.patlang`), replacing the class facts: one
   forward must analysis gives each slot certainly holding an int its
   bounds, and each bool what holds where it is true or false. Back edges
   widen. A function's summary carries its result's bounds, computed from
   its body before ownership, without its callees' (that would need rounds
   over the call graph). Measured, cycles a round:

   | | before | after |
   |---|---|---|
   | `k * 3 - k + i` under `i < n` | 10.9 | 8.5 |
   | `vec_new()` made and dropped | 3,140 | 3,030 |
   | `[i, 2]` made and dropped | 1,140 | 1,000 |
   | five comparisons of required ints | 11.4 | about 11 (noise) |

   The analysis is linear in the length of a function whose ints are few
   at a time (`rt_big_frame`, 3,000 to 12,000 `if`s: 0.46 s to 1.9 s). Its
   cost grows as blocks times ints live at once: 2,000 ints live through
   200 `if`s took 18.6 s, a quarter of that at half the size. A real
   function has far fewer: the compiler's own build spent 99 s of CPU
   generating code, against 129 s before (not under the same load), and
   `rt_big_frame` builds uncached in the same 3 minutes. Dropping a variable's entry after its last use would
   bound it by what is live.

   Then, the same day, the allocator. Its sizes had no upper bound, so
   `16 + payload` might overflow and everything after it stayed generic.
   `rt_alloc` now stops the program, out of memory, for a payload above
   2^56 bytes (`rt_address_bytes`, more than any address space), and the
   size helpers require ints within that. Addresses and block counts are
   added with `word_add`. Three changes to the analysis made the bounds
   reach the code:
   - narrowing: after the widened fixpoint, two rounds recompute each
     block's entry from its predecessors in order, which takes back the
     bound a loop's test sets (`rt_class_steps`'s `j < 4`);
   - `word_shr` of a bounded word, and `mem_load_byte`, have bounds;
   - summaries use their callees' bounds: functions go by call levels,
     each after those it calls, cycles cut. A cheap test first skips a
     function whose returns cannot be ints (2,056 of the compiler's 2,480
     functions; it is stricter than the analysis for one, which is safe).
     The compiler's summaries take 2.1 s, against 2.5 s before ranges.

   `rt_alloc`'s code went from 3,125 lines to 1,916 with no overflow test;
   `[i, 2]` made and dropped from about 990 cycles to 720, a vec from 3,030
   to 2,830.
3. **Registers**, as below, reordered 2026-12-05 after a first try.

   Keeping a slot's data word in a callee-saved register works: code
   reaches a slot by three forms only (`mov R, [rbp-N]`, `mov [rbp-N], R`,
   `push qword [rbp-N]`), so a register is a rewrite of those, and a local
   that only ever holds an int needs no type word at all. The whole runtime
   built so ran correctly. But it gained about 10% on a summing loop and
   nothing elsewhere, slightly less than nothing where short helpers paid
   the save and restore. The loop was about 70 instructions, so it was
   limited by their number, not by memory latency: type words copied from
   slot to slot, temporaries cleared after a move, `i < n` made into a bool
   and copied before the branch (19 instructions), `i + 1` through two
   temporaries (about 20). The register code is kept in a stash
   (`#285 step 3: slots' data words in callee-saved registers`).

   So the moves came first (owner, 2026-12-05). `xv_fuse` (`x64.patlang`)
   rewrites the owned IR before code generation, where the values are
   inline and an operation can neither unwind nor give a heap value: the
   operation reads a variable where it stands, where the ownership stage
   would take it out into a temporary; writes its result where it moves
   to; reads an int constant as an immediate; a comparison only a branch
   reads becomes a compare and a jump; and inline temporaries are not
   cleared. Measured, cycles, the cheapest of four runs on a machine at
   33-43% load:

   | | before | after |
   |---|---|---|
   | summing loop | 8.3 | 4.5 |
   | `k * 3 - k + i` loop | 13.3 | 6.1 |
   | `vec_new()` made and dropped | 3,255 | 2,342 |
   | `[i, 2]` made and dropped | 815 | 468 |
   | `1/3 + 2/7` | 7,255 | 4,359 |
   | `mod_make(i, 2^62)` | 1,821 | 1,015 |
   | `fib(12)` | 6,594 | 6,906 |

   A loop counting up to an int is 12 instructions, from about 45. `fib`
   is 3 to 5% slower in paired runs, with a dead `let` shifting its code or
   without; its code is the old code less five dead clears, and it calls
   nothing on its fast path, so the cause is not known. Registers come
   back once the loops are short enough for latency to count.

   Registers came back on the fused code (2026-12-06), with three changes
   to the stashed version. `xv_reg_slots` weighs the code as emitted, so a
   temporary fusion took away wins no register, and any slot used inside a
   loop qualifies: one read of `n` a round was under the old threshold of
   3. A local's type word is left out when every read of it finds an int
   (`read_int`, from the range facts), so a clear no read sees no longer
   keeps it; the stash asked for every write to store an int, which a
   cleared local never met. And `xv_reg_word` mapped a type word at
   `16s + 16` to slot `s - 1`; with few implied type words that never
   showed, and with more of them it made `rounds` read a unit. Fusion also
   took in the word primitives, whose temporaries had filled the registers.
   Cycles, the cheapest of four paired runs on an idle machine:

   | | fused | fused, registers |
   |---|---|---|
   | summing loop | 3.80 | 3.75 |
   | `k * 3 - k + i` loop | 5.17 | 3.96 |
   | `vec_new()` made and dropped | 1,948 | 1,940 |
   | `[i, 2]` made and dropped | 397 | 389 |
   | `1/3 + 2/7` | 3,652 | 3,633 |
   | `mod_make(i, 2^62)` | 837 | 875 |
   | `fib(12)` | 5,362 | 5,285 |

   The summing loop's `q` grows without bound, so it is not an int and its
   `+` keeps the overflow test and the type checks. `mod_make`'s path saves
   no register and runs fewer instructions than before (its helpers' word
   primitives fused), so its 5% looks like code placement, as `fib`'s did.
   `count_to`'s loop is 11 instructions, every value in a register. What is
   left in such loops is a type word loaded for a store that was dropped
   (`mov rcx, 2`), and a compare of an implied type word with 2.

Each step is measured before the next, with the fixtures under "Measuring".

## A small list made and dropped (#273, 2026-12-09)

`[i, i, i]` made and dropped costs about 250 cycles on Linux (about 2,100
when #273 was opened; the steps above took most of it). By stages,
compiled, the cheapest of seven rounds of 100,000 (Windows reads about
twice Linux's cycles throughout, a bare call included):

| stage | Linux |
|---|---|
| `rt_alloc` + `rt_free` | 88 |
| a list's block instead | +10 |
| `rt_finalize` instead of `rt_free`, no elements | +90 |
| three int elements released | +20 |
| made a value, its elements set, released through `rt_release` | +45 |

`rt_finalize` and `rt_finalize_one` took `cls` and the block as any value:
their `require` said `cls >= 0` and `block != 0`, so every comparison of
`cls` kept its type tests and fallback call. Requiring
`value_class(cls) == 2` and `value_class(block) == 2` there (every caller
passes a `word_and` or a `mem_load`), and the same of the words
`rt_release`, `rt_release_last`, `rt_retain`, `rt_free`,
`rt_release_value_at` and `rt_list_release_elements` take, shrank
`rt_finalize_one` from 4,246 lines of assembly to 1,078 and `rt_finalize`
from 2,384 to 1,430. Finalizing an empty list went from about 186 cycles to
148, and `[i, i, i]` from about 247 to 224, on a machine at 32 to 88% load,
the two builds timed in turn.

What is left is spread over the helpers' bodies, as above, and step 3's
registers. On Windows each `rt_context` is an `extern_call` of
`TlsGetValue` (18 cycles against Linux's 6), and making and dropping a list
fetches it three times (`rt_alloc`, `rt_finalize`, `rt_free`).

## The first proposal, in three steps

### 1. Kinds from `require`

After `require value_class(p) == 2` (or a conjunction containing it), `p` is
an int on every path that goes on: `rt_contract_failed` calls `rt_stop`,
which exits or, inside a world call, returns the unwinding mark, and the
`unwound` test after the call sends that to the unwind tail. Checked
2026-12-03 in `core.patlang` and the IR of `rt_modw_of_int`.

So the kind analysis (`xv_kind_analysis`) treats the edge out of a
contract's failure branch as unreachable, and a `value_class(p) == 2` test
that held on the way in as a write of an int to `p`. Most runtime helpers
already state it; those that state `p >= 0` alone would gain by adding it,
which also strengthens their contracts.

Expected effect: the arithmetic and comparisons in helpers like
`rt_class_index`, `rt_size_class`, `rt_cycle_index_off` and `word_*` callers
become the machine instruction.

Risk: none to correctness if the analysis only uses tests that dominate the
use. Constant-time check unaffected (it reads the IR before ownership).

### 2. Return kinds across functions

A whole-program pass before code generation records, for each function,
whether every `return` gives a known int (by the same analysis, iterated to
a fixed point over the call graph, starting from "unknown"). A call of such a
function writes a known int. `jobs.patlang` already hands each function's
job the program facts (`xv_facts_used`), so this is one more fact.

Shadowing keeps this sound: a program function named like a runtime one is
renamed (`lw_shadowing`), so a call by name is always to the function the
fact describes. A closure call (`callv`) stays unknown.

Expected effect, with step 1: `rt_alloc`'s `size`, `ctx` and `idx`, and
`rt_free`'s, are known ints, so the allocator's bodies cost about their
logic. Every list, string, closure and vec pays the allocator.

Risk: the compiler's cache keys. A function's code now depends on another
function's return kind, so the fact must be part of the job's key, or a
change to a callee's return kind would leave a stale chunk. The `compiler`
unit's two-generation check would catch it, but the cache in day-to-day use
would not.

### 3. Known ints in registers

Within a function, the slots the analysis proves int keep their data word in
a callee-saved register (rbx, r12 to r15; the type word is implied), chosen
from the slots used inside loops, the busiest first. The function saves the registers it
uses in its prologue and restores them at each `return` and at the unwind
tail. The rest of a slot's life does not change: it is never released (it is
inline), and a call passes it by pushing the register with a type word of 2.

Expected effect: a tight int loop from about 7 cycles a round to 2 or 3, and
the same in every runtime helper's loops (`rt_mag_cmp`, `rt_bigint_eq`,
`rt_lb_*`, the regex VM).

Risk: the largest of the three. Every instruction form in `x64.patlang`
that reads `xv_t(s)` or `xv_d(s)` needs the register form, and
`bootstrap/ir_reader.py` (which reads the IR, not the assembly) is
unaffected, but the generated code of the compiler itself changes, so the
`compiler` unit builds a third generation. Windows Defender quarantined one
compiler built after a code-generation change (#285, 2026-11-29); a release
build is checked before it is published.

### Measuring

Before and after each step, with the same fixtures: `rt_alloc` + `rt_free`,
`vec_new` made and dropped, `[1, 2]` made and dropped, `1/3 + 2/7`, a loop
adding up k, `mod_make(i, 2^62)`, the regex pass on the crawl page, and the
ray tracer's cylinders scene (40 s, checksum 203247). Each step gets a cost
scenario like `vi_index_cost`, with sizes or ratios leaving a factor of two
on both sides.

## Two smaller questions, answered 2026-12-04

The owner's answers: yes to both. A fifth constant-time mark is fine (the
Python bootstrap readers follow the PatLang tools, not the other way round),
and a vec joins the registry only once it holds a heap value, since the
collector is there to keep the heap tidy and a vec of ints can close no cycle.
Steps 1 to 3 go ahead as far as keeping ints in registers proves feasible.

- **Marking a word secret without memory.** `rt_modw_secret` allocates and
  frees an 8-byte cell so the constant-time check sees the word as secret,
  about 450 cycles of `mod_make(i, 2^k)`'s 1,920 and more next to other
  branches. A primitive `ct_secret_word(x)`, giving x and marking it a
  secret raw word, would remove it. It touches `ir.patlang`, `x64.patlang`,
  `wasm.patlang`, the interpreter, `ct.patlang`, `bootstrap/ir_reader.py` and
  `bootstrap/ir_wasm.py`, and the installed compiler must know it before the
  runtime uses it. Is a fifth constant-time mark acceptable?

  Done 2026-12-06. `ct_secret_word(x)` gives x's data word, as `value_data`
  does, so it is one of the runtime's own primitives; the check takes what it
  gives as a secret raw word. `rt_modw_secret` is gone: `rt_modw_of_int` and
  `rt_mod_int_like` call the primitive. Cycles a call, cheapest of four paired
  runs (machine at 35% load):

  | | with the cell | `ct_secret_word` |
  |---|---|---|
  | `mod_make(i, 2^62)` | 1,012 | 380 |
  | `mod_make(i, 256)` | 862 | 338 |
  | `mod_make(i, 2^64)` | 2,377 | 1,849 |
  | `rt_modw_of_int(62, i)` | 632 | 237 |

  The saving, about 630 cycles, is more than the 450 estimated from the
  cell's allocation and free alone.
- **Registering a vec lazily (done).** A vec can close a cycle only once it
  holds a value that holds values, so it joins the registry then
  (`rt_vec_admit` in `cells.patlang`, called by `vec_push`, `vec_set` and
  `vec_extend`; its index at 40 is -1 until it joins). The inline `vec_set`
  and `vec_push` store the value, then call `rt_vec_admit` only when the vec
  is not registered and the value holds values, so a vec of ints or strings
  never registers. A vec of ints made and dropped went from about 3,100 to
  2,700 cycles; one given a list costs about what it did (3,750 to 4,100,
  within the noise of a machine at 35% load), where sending that first push
  to the runtime's `vec_push` had cost about 420 more.
  (`rt_vec_registry`, `ownership.feature`.)
