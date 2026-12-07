# dom

A page as a tree of nodes, with the structure of a browser's DOM: elements
with attributes and children, and text nodes. A program builds the tree with
the familiar operations, queries it by tag, id and class, and writes it out as
HTML. HTML of the kind it writes can be read back into a tree.

```patlang
include "../packages/dom/dom.patlang"

let page = dom_page("Results")
let body = dom_body(page)
let h = dom_append(body, dom_element("h1"))
dom_set_text(h, "Fish & chips <today>")
let ul = dom_append(body, dom_element("ul"))
dom_set_attr(ul, "id", "menu")
let li = dom_append(ul, dom_element("li"))
dom_set_attr(li, "class", "item hot")
dom_set_text(li, "cod")

print(dom_to_html(body))
# <body><h1>Fish &amp; chips &lt;today&gt;</h1><ul id="menu"><li class="item hot">cod</li></ul></body>
print(dom_tag(dom_by_id(page, "menu")))     # ul
write_file("results.html", dom_document_html(page))
```

## Escaping

Escaping happens once, in the writer. Every text node and attribute value is
escaped as it is written, so a value put in a text node is text in the page,
whatever characters it holds, and a program never escapes anything itself.
Element and attribute names are checked when they are given: a name is a
letter followed by letters, digits, `-`, `_`, `:` or `.`, and anything else is
refused, since it could turn the name into markup. The text of `script` and
`style` is written as it is, and text that would end such an element early is
refused.

## Functions

- Making nodes: `dom_element(tag)`, `dom_text(s)`, and `dom_page(title)`, an
  `html` element holding a head (charset and title) and an empty body, which
  `dom_body(page)` finds.
- Changing them: `dom_append(parent, child)` gives back the child, so
  `let li = dom_append(ul, dom_element("li"))` works. `dom_set_text(node, s)`
  replaces an element's children with one text node, as setting a browser's
  `textContent` does. `dom_set_attr(node, name, value)` keeps attributes in
  the order they were first set.
- Reading them: `dom_tag`, `dom_children`, `dom_get_attr` (`""` when it is
  not set), `dom_has_attr`, `dom_has_class` and `dom_text_content`, the text
  of a node and everything below it.
- Queries, each in document order: `dom_elements(root)`, every element at or
  below root; `dom_by_tag(root, tag)`; `dom_by_class(root, c)`; and
  `dom_by_id(root, id)`, the first match or `false`.
- Writing: `dom_to_html(node)` writes a node and everything below it, and
  `dom_document_html(root)` a whole page with its doctype.
- Reading back: `dom_from_html(html)` gives the first element of the HTML as a
  tree, unescaping text except inside `script` and `style`, and skipping a
  doctype or comment. `dom_from_html_spans(html)` also gives each node the
  character positions it came from, in its `start` and `end` fields.

`html_scan.patlang` is the tokenizer `dom_from_html` uses, and can be used on
its own for small edits to markup without a tree: `html_tokenize`, the
`html_find_*` functions, `html_attr_get` and `html_attr_set`, and
`html_serialize` to write the tokens back. It expects well-formed markup, with
double-quoted attributes and correctly nested tags, and is no general HTML
parser.

## Tests

`self_hosting/dom_selftest.patlang` builds pages, queries them, writes them
out escaped and reads them back. The gates run it with the selftests:

```
self_hosting/build/v2_interp.exe self_hosting/tools/run_selftests.patlang self_hosting/dom_selftest.patlang
```
