# text_structure

The structure of a text: sections, headings, paragraphs, lists, code and
sentences, read from plain text, Markdown, HTML, Gherkin feature files and
PatLang source. Any unit can be found by an address ("the second sentence of
the first paragraph of the section titled Notes") and edited by it. A tree can
be carried past edits, re-reading only what they touched, and the structure
can be put in a logic store for rules about the writing and goals over it.

It depends on the file_marshal package, for edits by context and the files
service, and on the dom package, for HTML.

```patlang
include "../packages/text_structure/goals.patlang"

let text = bytes_from_str("# Notes" + chr(10) + chr(10) + "Mr. Smith arrived. He sat down." + chr(10))
let st = ts_structurer()
let tree = ts_markdown(st, text)

let got = ts_find(tree, [["section", "Notes"], ["paragraph", 1], ["sentence", 2]])
let u = got[1]                                   # got[0] is "ok"
print(bytes_to_str(bytes_slice(text, u[1], u[2] - u[1])))    # He sat down.

let r = fm_apply_batch(text, [ts_edit_for(text, u, "He stood up.")])
print(bytes_to_str(r[1]))      # ... Mr. Smith arrived. He stood up.
```

"Mr." does not end a sentence: see Sentences below.

## Units and addresses

A unit is `[kind, start, end, attrs, children]`: its kind (`document`,
`section`, `heading`, `paragraph`, `sentence`, `list`, `item`, `code`, `quote`,
`table`, `break`, and each format's own), its range in the text's UTF-8 bytes
(end not included), its attributes as `[[key, value], ...]`, and the units
inside it, in order.

An address is a list of steps, each `[kind, n]` (the nth unit of that kind
among the children, counting from 1) or `[kind, title]` (the one with that
title). A step's kind may be `"*"` for any kind. `ts_find(tree, address)`
gives `["ok", unit]` or `["none", reason]`, `ts_all(tree, kind)` every unit of
a kind in order, and `ts_walk` walks the tree.

## Reading a text

Make the structurer once with `ts_structurer()`, then:

- `ts_plain(st, bytes)`: paragraphs at blank lines, and sections at lines
  underlined with `=` or `-`;
- `ts_markdown(st, bytes)`: CommonMark's blocks, as far as the units go. A
  nested list is read as one list whose items keep their indent, and HTML
  blocks and reference definitions are read as paragraphs;
- `ts_html(st, bytes)`: `[tree, root]`, read through the dom package, each
  unit linked to its node (`ts_node_of(unit)`, `ts_unit_of(tree, node)`);
- `ts_gherkin(st, bytes)`: Feature, Rule, Scenario and Examples as sections,
  and steps, doc strings, tables and comments as units of their own;
- `ts_patlang(st, bytes)`: functions, classes, comments and statements, with
  `# ---- name ----` comments as section headings.

## Sentences

Sentences are found by Unicode's sentence boundary rules (UAX #29, Unicode
18.0), which pass every line of Unicode's own conformance test, with two
tailorings: a line break inside a paragraph counts as a space, and no sentence
ends straight after one of CLDR's English abbreviations ("Mr.", "e.g.",
"U.S.", ...). A sentence's range leaves out the spaces after it, so replacing
a sentence keeps the space before the next one. They are found across a
paragraph's lines, and across inline elements in HTML.

## Edits by address

- `ts_edit_for(text, u, new)` replaces a unit's bytes, `ts_delete(text, u)`
  removes it, `ts_insert_before` and `ts_insert_after` add text beside it,
  and `ts_move(text, u, target, after, sep)` moves it, as a batch of two edits.
- Each gives file_marshal edits, with the unit's surrounding bytes as context
  and its position as a hint. Apply them with `fm_apply_batch`, or send them
  to the files service, which carries them past other clients' edits.
- `ts_update(st, tree, new_text, shifts)` carries a tree past the edits' shifts,
  reading again only the blocks they touched and those either side.

## Facts and goals

- `facts.patlang` puts a document's structure in a logic store
  (`ts_to_facts`), with rules about the writing (`ts_add_document_rules`), and
  keeps the facts current after edits (`ts_facts_update`), each unit keeping
  its id (`ts_number`, `ts_renumber`).
- `goals.patlang` plans a goal over a document from its facts and carries the
  plan out as one batch of edits. `ts_fill_sections` makes every section have
  content, and `ts_pursue_sections` does the same for a Markdown file the
  files service keeps.

## Tests

`spec/` holds a feature file for each part: structure, sentences (Unicode's
test, from `data/`), HTML, Gherkin, PatLang source, updates and facts. From the
repository root:

```
self_hosting/build/v2_interp.exe packages/text_structure/spec/run_spec.patlang
```

The design is in `docs/plans/text-structure.md`.
