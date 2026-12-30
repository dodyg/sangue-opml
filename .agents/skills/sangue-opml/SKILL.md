---
name: sangue-opml
description: Parse and write OPML 2.0 subscription lists and outlines in Blood with the pure sangue-opml library. Use when a Blood task needs OPML parsing, subscription extraction, outline trees, OPML serialization, or adding sangue_opml as a dependency.
---

# sangue-opml

Use `sangue_opml` (namespace `sangue.opml`) to parse and write OPML 2.0 in Blood. The library is pure Blood: `caps: []`, no FFI, no I/O, no external dependencies besides `sangue_xml`, and it never fetches external resources.

## Add the dependency

Both `sangue_opml` and `sangue_xml` must be resolvable:

```blood
Package {
    name: "my-app"
    deps: [
        Dep { name: "sangue_xml", source: .Path { path: "../sangue-xml" } }
        Dep { name: "sangue_opml", source: .Path { path: "../sangue-opml" } }
    ]
}
```

Keep `caps` off the library. Only a program/CLI `main` that reads files or stdio needs `.Fs` / `.Stdio` (and `.Env` for `std.os.args()`).

## Package at a glance

- **Library:** `sangue_opml` v0.1.0, namespace `sangue.opml`, `caps: []`, dependency `sangue_xml` (XML 1.0 + Namespaces parser/writer).
- **Workspace members:** `.` (library), `cli/` (`sangue_opml.cli`, entry `sangue.opml.cli.main`, caps `.Fs`, `.Env`, `.Stdio`), `examples/` (`sangue_opml.examples`, entry `sangue.opml.examples.main`, caps `.Stdio`), `vendor/sangue-xml` (`sangue_xml` git submodule, branch `feat/xml-parser`).
- **Source files:** `model.blood`, `parse.blood`, `write.blood`, `xml_out.blood`, `options.blood`, `error.blood`; tests in `parse_tests.blood` and `write_tests.blood`.

## Quick recipes

### Parse and list subscriptions

```blood
fn subscription_lines(input: str) -> str fails { sangue.opml.Error } {
    let doc: sangue.opml.Document = sangue.opml.parse(input)?
    let out: str = std.text.with_capacity(256u64)
    for url in doc.rss_urls() {
        out.push(url)
        out.push("\n")
    }
    out
}
```

`parse` takes UTF-8 text. `parse_bytes(bytes)` handles files, networks, and stdin: it detects UTF-8, UTF-16 LE/BE, US-ASCII and ISO-8859-1, strips a BOM, and normalizes CRLF/CR.

### Read the model

```blood
let doc = sangue.opml.parse(input)?
let title: str = doc.head.title ?? ""
for o in doc.body {
    let text: str = o.text
    if o.is_rss() {
        let feed: str = o.xml_url ?? ""
    }
    for child in o.children {
        // nested outlines
    }
}
```

- `Document { version, head, body, attributes }`
- `Head { title, date_created, date_modified, owner_name, owner_email, owner_id, docs, expansion_state, vert_scroll_state, window_top, window_left, window_bottom, window_right, extra }`
- `Outline { text, kind, is_comment, is_breakpoint, created, category, description, xml_url, html_url, url, language, title, version, attributes, children }`
- `kind` is the `type` attribute; compare with `o.type_is("rss")` (case-insensitive), `o.is_rss()`, `o.is_link()`, `o.is_include()`.
- `o.categories()` splits the `category` attribute on commas.
- Unknown outline attributes are in `o.attributes`; unknown/extension head elements are in `doc.head.extra` with prefix and namespace URI. Dates stay as raw RFC 822 strings. `text` is XML-decoded only, not HTML-decoded.

### Write

```blood
let out: str = sangue.opml.write(doc)
let compact: str = sangue.opml.write_with(doc, sangue.opml.WriteOptions { declaration: false, pretty: false })
```

The writer emits canonical OPML 2.0 with UTF-8 declared, tab-indented (or compact), self-closing empty elements, canonical attribute/head order, escaped values, validated extension names, and regenerated namespace declarations for extension head elements. Parse → write → parse preserves version, head fields, unknown attributes, extension head elements, and outline order; see README for what is normalized/dropped.

### Options and limits

```blood
let doc = sangue.opml.parse_with(input, sangue.opml.Options {
    strict: true
    max_outline_depth: 64u32
    max_field_bytes: 65_536u32
})?
```

Defaults are hardened: `reject_doctype: true`, `xml.external_entities = .Forbid`, `xml.max_entity_declarations = 0`, input 8 MiB, XML depth 128, `max_outlines` 200,000, `max_attributes_per_outline` 128, `max_field_bytes` 1 MiB. `strict: true` enforces required `version` (`1.0`, `1.1`, `2.0`), `head`, outline `text`, `rss`→`xmlUrl`, `link`/`include`→`url`, boolean/integer/expansionState formats, no repeated head/body/head sub-elements, no unknown non-namespaced head elements, no unexpected core elements.

### Errors

`parse*` fail with `sangue.opml.Error { code, offset, line, column, message }` (`std.Show`). Codes: `.NotOpml`, `.MissingBody`, `.MissingText`, `.DtdForbidden`, `.ExternalEntity`, `.LimitExceeded { limit }`, `.Xml { xml }`, `.Encoding { xml }`, and strict codes `.MissingVersion`, `.UnsupportedVersion`, `.MissingHead`, `.EmptyBody`, `.DuplicateElement`, `.UnknownHeadElement`, `.UnexpectedElement`, `.MissingAttribute`, `.InvalidAttribute`.

## CLI

```powershell
blood build sangue.opml.cli.main -o .\sangue-opml.exe
.\sangue-opml.exe check input.opml       # ok version=2.0 outlines=13; exit 1 + line:col: error on failure
.\sangue-opml.exe format input.opml      # canonical OPML to stdout
.\sangue-opml.exe subscriptions input.opml
.\sangue-opml.exe bench input.opml 5
```

## Do / don't

- Do use `parse_bytes` for files, network, and stdin.
- Do use `parse_with(..., Options { strict: true })` when you need spec validation, not just well-formed OPML.
- Do treat URLs in `xmlUrl`/`htmlUrl`/`url` as data: the library performs no I/O and resolves no includes.
- Don't expect comments, PIs, DOCTYPE, entity declarations, or original encoding to round-trip.
- Don't HTML-decode `text`; encoded HTML markup is data.
- Don't rely on namespace prefixes of unknown attributes on `<opml>`/`<outline>`; they are reduced to local names.

## Working in the sangue-opml repository

From the repository root (Blood 0.0.28+):

```powershell
blood check
blood lint
blood test
blood build sangue.opml.cli.main -o .\sangue-opml.exe
blood build sangue.opml.examples.main -o .\sangue-opml-examples.exe
pwsh -File scripts\verify.ps1
```

Keep the library at `caps: []`; parse XML only through `sangue_xml`; add a test for every new limit, security behavior, or writer rule. The research and decision record is `docs/design.md`. See `references/api.md` for the complete API listing and `README.md` for the user guide.
