# sangue-opml

**Version 0.1.0** · A pure-[Blood](https://blood-lang.org) parser and writer for [OPML 2.0](https://opml.org/spec2.opml), built on [sangue-xml](https://github.com/dodyg/sangue-xml).

`sangue-opml` reads OPML 2.0 documents (including OPML 1.0 and 1.1 files) into a typed tree and writes canonical OPML 2.0 XML. The library package `sangue_opml` (namespace `sangue.opml`) has `caps: []`: no FFI, no I/O, and no dependencies beyond `sangue_xml`. It never fetches external resources.

- **Spec coverage:** `<opml version>`, required `<head>` and `<body>`, all 13 head metadata elements, every outline attribute in OPML 2.0, nested outline trees (depth-limited), subscription lists (`rss`, `link`, `include`), and a strict mode that enforces the spec's required elements, attributes, and value formats.
- **Safe by default:** DOCTYPE rejected before parsing, external entities forbidden, custom entity declarations refused, entity-expansion budgets, and hard limits on outline depth, outline count, attributes per outline, and field size. Malformed or hostile input fails with a typed `Error`, never a trap.
- **Lossless where it matters:** unknown root attributes, unknown outline attributes, unknown or extension head elements (with namespace prefix and URI), `expansionState`, the document version, and raw RFC 822 date strings survive a parse → write → parse round trip.
- **Clear diagnostics:** `Error { code, offset, line, column, message }` with 1-based line and column positions.
- **Deterministic writer:** canonical attribute and head-element order, self-closing empty elements, tab-indented pretty output or compact one-line output, escaping that drops characters XML 1.0 forbids, and name validation that stops model data from injecting markup.
- **Ready-to-use CLI:** `check`, `format`, `subscriptions`, and `bench`, plus an agent skill for coding assistants.

## Quick start

Add the library to a Blood package. Both `sangue_opml` and its `sangue_xml` dependency must be resolvable; while developing locally, point them at checkouts:

```blood
Package {
    name: "my-app"
    deps: [
        Dep { name: "sangue_xml", source: .Path { path: "../sangue-xml" } }
        Dep { name: "sangue_opml", source: .Path { path: "../sangue-opml" } }
    ]
}
```

From Git, name the branch, tag, or commit that contains the library:

```powershell
blood pkg add github:dodyg/sangue-opml --branch main --name sangue_opml
blood pkg add github:dodyg/sangue-xml --branch feat/xml-parser --name sangue_xml
```

This repository's own workspace resolves `sangue_xml` from the `vendor/sangue-xml` git submodule (branch `feat/xml-parser`); its manifest uses a bare `Dep { name: "sangue_xml" }`.

Parse and list subscriptions (namespace `sangue.opml`):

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

Use `parse_bytes` for data from a file, network, or stdin. It detects UTF-8, UTF-16 LE/BE (with or without BOM), US-ASCII, and ISO-8859-1, strips a BOM, and normalizes CRLF/CR to LF:

```blood
let doc = sangue.opml.parse_bytes(bytes)?
```

Read the model:

```blood
let doc: sangue.opml.Document = sangue.opml.parse(input)?
let head: sangue.opml.Head = doc.head
let title: str = head.title ?? ""
let outlines: Vec<sangue.opml.Outline> = doc.body

for o in outlines {
    if o.is_rss() {
        let url: str = o.xml_url ?? ""
        // o.title, o.html_url, o.description, o.language, o.version, o.children ...
    }
}
```

Write it back:

```blood
let out: str = sangue.opml.write(doc)
let compact: str = sangue.opml.write_with(doc, sangue.opml.WriteOptions { declaration: false, pretty: false })
```

### Handling errors

`parse*` fail with `sangue.opml.Error`:

```blood
try {
    let doc = sangue.opml.parse(input)?
    sangue.opml.write(doc)
} catch {
    e => "line ${e.line}, column ${e.column}: ${e.message}"
}
```

| Field | Meaning |
|---|---|
| `code` | `ErrorCode`: `.NotOpml`, `.MissingBody`, `.MissingText`, `.ExternalEntity`, `.DtdForbidden`, `.LimitExceeded { limit }`, `.Xml { xml }`, `.Encoding { xml }`, and the strict-mode codes below |
| `offset` | 0-based byte offset in the normalized document text (BOM removed, LF line ends, UTF-8) |
| `line` | 1-based line number |
| `column` | 1-based Unicode scalar column |
| `message` | Human-readable diagnostic |

`Error` implements `std.Show`, so `"$e"` and interpolation work directly. XML failures from `sangue.xml.Error` are mapped to `.Xml { xml: ... }` or `.Encoding { xml: ... }`, keeping the original position; XML limit failures become `.LimitExceeded { limit }`.

## Packages

| Path | Package | Entry | Caps | Purpose |
|---|---|---|---|---|
| `.` | `sangue_opml` | — (library) | `[]` | OPML model, parser, writer, and helpers |
| `cli/` | `sangue_opml.cli` | `sangue.opml.cli.main` | `.Fs`, `.Env`, `.Stdio` | `check`, `format`, `subscriptions`, `bench` |
| `examples/` | `sangue_opml.examples` | `sangue.opml.examples.main` | `.Stdio` | Runnable usage example |
| `vendor/sangue-xml` | `sangue_xml` | — (library) | `[]` | XML 1.0 + Namespaces parser and writer dependency (git submodule, `feat/xml-parser`) |

`workspace.blood` groups the library, the CLI, the examples, and the vendored `sangue_xml`. The library package declares `version: "0.1.0"`, `caps: []`, and `deps: [Dep { name: "sangue_xml" }]`; only the CLI and examples have capabilities.

The packaged agent skill is `.agents/skills/sangue-opml/` (`SKILL.md` plus `references/api.md`). To make it available to agents in other projects on this machine:

```powershell
Copy-Item -Recurse .agents\skills\sangue-opml $HOME\.agents\skills\
```

Agents working inside this repository should read [AGENTS.md](AGENTS.md).

## Library API

Everything public is in namespace `sangue.opml`.

```blood
pub fn parse(src: str) -> Document fails { Error }
pub fn parse_bytes(bytes: [u8]) -> Document fails { Error }
pub fn parse_with(src: str, options: Options) -> Document fails { Error }
pub fn parse_bytes_with(bytes: [u8], options: Options) -> Document fails { Error }
pub fn write(doc: Document) -> str
pub fn write_with(doc: Document, options: WriteOptions) -> str
pub fn Options.default() -> Options
pub fn WriteOptions.default() -> WriteOptions
```

### Model

All model types derive `Eq` and `Show`, and `WriteOptions` derives `Copy`, so documents can be compared and printed directly.

```blood
pub struct Document {
    pub version: str = "2.0"            // the <opml version> attribute
    pub head: Head = Head {}
    pub body: Vec<Outline> = []         // the <body> outlines
    pub attributes: Vec<Attribute> = [] // unknown attributes of <opml>
}

pub struct Head {
    pub title: Option<str> = .None
    pub date_created: Option<str> = .None     // raw RFC 822 string
    pub date_modified: Option<str> = .None    // raw RFC 822 string
    pub owner_name: Option<str> = .None
    pub owner_email: Option<str> = .None
    pub owner_id: Option<str> = .None
    pub docs: Option<str> = .None
    pub expansion_state: Option<Vec<u32>> = .None  // parsed line numbers
    pub vert_scroll_state: Option<i64> = .None
    pub window_top: Option<i64> = .None
    pub window_left: Option<i64> = .None
    pub window_bottom: Option<i64> = .None
    pub window_right: Option<i64> = .None
    pub extra: Vec<HeadElement> = []          // unknown / extension head elements
}

pub struct Outline {
    pub text: str
    pub kind: Option<str> = .None        // the type attribute (rss, link, include, ...)
    pub is_comment: Option<bool> = .None
    pub is_breakpoint: Option<bool> = .None
    pub created: Option<str> = .None     // raw RFC 822 string
    pub category: Option<str> = .None    // comma-separated categories, as written
    pub description: Option<str> = .None
    pub xml_url: Option<str> = .None
    pub html_url: Option<str> = .None
    pub url: Option<str> = .None
    pub language: Option<str> = .None
    pub title: Option<str> = .None
    pub version: Option<str> = .None
    pub attributes: Vec<Attribute> = []  // unknown outline attributes, in order
    pub children: Vec<Outline> = []      // nested outlines, in order
}

pub struct Attribute { pub name: str, pub value: str }

pub struct HeadElement {
    pub name: str
    pub value: str
    pub prefix: str = ""
    pub uri: str = ""
}

pub const NS_OPML: str = "http://opml.org/spec2"
```

Notes:

- `text` is XML-decoded character data and is **not** HTML-decoded, because OPML allows encoded HTML markup in `text`. A literal `&amp;amp;` in the source stays `&amp;`.
- Dates are kept as the original strings, not parsed into timestamps, so they round-trip unchanged.
- `kind` holds the `type` attribute as written; compare it with `o.type_is("rss")` (ASCII case-insensitive, as the spec requires).
- `isComment` and `isBreakpoint` are normalized to `bool`; absence stays `.None`.
- `expansionState` is parsed into numbers with whitespace around items tolerated; an empty element is `.Some([])`.
- Unknown/extension head elements keep their local name, text content, and namespace prefix and URI. Prefixes on unknown attributes on `<opml>` and `<outline>` are dropped to the local name.

### Helpers

| Function | Result |
|---|---|
| `Outline.type_is(o, kind)` | Whether the `type` attribute equals `kind`, ignoring ASCII case |
| `Outline.is_rss(o)`, `is_link(o)`, `is_include(o)` | Type shortcuts |
| `Outline.categories(o)` | The `category` attribute split on commas, trimmed, empty items dropped |
| `Document.outline_count(d)` | Total `<outline>` elements at every depth |
| `Document.rss_urls(d)` | `xmlUrl` of every `type="rss"` outline, depth-first, in document order |
| `Outline.new(text)`, `Head.empty()`, `Document.new()` | Value constructors |

### Options and limits

`sangue.opml.Options` is the parse profile. Defaults are hardened for untrusted files:

| Field | Default | Meaning |
|---|---|---|
| `xml` | `sangue.xml.Options` (8 MiB input, depth 128, 200,000 nodes, 128 attributes/element, 1 MiB tokens, no entity declarations, amplification 20, external entities `.Forbid`) | Limits handed to `sangue.xml.parse_bytes_with` |
| `max_outline_depth` | `128` | Maximum nesting depth of `<outline>` (top-level is depth 0) |
| `max_outlines` | `200000` | Maximum total `<outline>` elements |
| `max_attributes_per_outline` | `128` | Maximum attributes on one `<outline>` |
| `max_field_bytes` | `1048576` | Maximum size of one head value or outline attribute value |
| `reject_doctype` | `true` | Reject `<!DOCTYPE` in the prolog before XML parsing |
| `strict` | `false` | Enforce the spec's required elements, attributes, and value formats |

```blood
let opts: sangue.opml.Options = sangue.opml.Options {
    max_field_bytes: 65_536u32
    strict: true
}
let doc = sangue.opml.parse_with(input, opts)?
```

### Strict mode

The default parse is tolerant of real-world files. With `strict: true` the parser fails on:

| Condition | Code |
|---|---|
| `<opml>` has no `version`, or a version other than `1.0`, `1.1`, or `2.0` | `.MissingVersion`, `.UnsupportedVersion` |
| `<head>` is missing, or an outline has no `text` attribute | `.MissingHead`, `.MissingText` |
| `<head>`, `<body>`, or a head sub-element repeats | `.DuplicateElement` |
| A non-namespaced head child is not defined by OPML 2.0 | `.UnknownHeadElement` |
| A non-`<outline>` core element appears in `<body>`, `<outline>`, or `<opml>` | `.UnexpectedElement` |
| `<body>` has no `<outline>` | `.EmptyBody` |
| `isComment` / `isBreakpoint` is not `true`/`false`, a numeric head value is not an integer, or `expansionState` is not a list of numbers | `.InvalidAttribute` |
| A `type="rss"` outline has no `xmlUrl`, or a `type="link"` / `type="include"` outline has no `url` | `.MissingAttribute` |

Namespace-qualified extension head elements are allowed in strict mode and preserved with prefix and URI. Lenient mode never fails on these conditions; instead, malformed known values are preserved (a malformed outline boolean goes to `attributes`; malformed head values go to `head.extra`), missing `version` normalizes to `2.0`, a missing `head` is empty, and duplicates keep the first known value.

### Security and robustness

- **No external resources.** `sangue_xml` never fetches external entities or DTDs; this library additionally rejects `<!DOCTYPE` before XML parsing (`reject_doctype`), forbids external references, and defaults `max_entity_declarations` to `0`.
- **Entity expansion bounded.** With a caller-raised entity limit, `sangue_xml`'s activation, amplification, expansion-byte, and depth budgets stop billion-laughs expansion (`.LimitExceeded { limit: .EntityExpansion }` or entity depth).
- **No stack overflow.** Outline recursion is capped by `max_outline_depth` and XML nesting by the XML limits; a limited document fails with `.LimitExceeded`.
- **Bounded memory.** Input bytes, node count, token size, attribute count, outline count, and field size are all capped; field text fails as soon as it passes `max_field_bytes`.
- **Errors, not traps.** Malformed XML, unsupported encodings, invalid characters, and limit violations return `Error` values with positions.
- **Writer cannot emit malformed markup from model data.** Extension element and attribute names must be plain unprefixed XML names; reserved, duplicate, or invalid names are skipped; values are escaped; namespace declarations are regenerated for extension head elements.

## Writing and round-trip rules

`write` emits `<?xml version="1.0" encoding="UTF-8"?>` and a pretty-printed document with tab indentation; `WriteOptions { declaration: false, pretty: false }` emits one compact line. Core OPML elements are written in no namespace. Head fields are written in spec order; outline attributes are written in the order `text`, `type`, `isComment`, `isBreakpoint`, `created`, `category`, `description`, `xmlUrl`, `htmlUrl`, `language`, `title`, `version`, `url`, then unknown attributes. Empty `<head>`, `<body>`, and leaf `<outline>` elements are self-closing.

What survives a parse → write → parse round trip: the version, every head field, unknown head elements (including prefix/URI), `expansionState` numbers, unknown root attributes, every outline attribute and unknown outline attribute, nested outline order, and text values (including non-ASCII and character-reference tabs/LF/CR in attributes).

What is normalized or dropped (inherent to the model and the XML writer):

- Formatting, attribute order, and head order become canonical; extra head elements move after the known head fields.
- XML comments, processing instructions, CDATA section boundaries, the DOCTYPE/entity declarations, and the original declared encoding are not preserved (output is UTF-8; entities are expanded).
- Namespace prefixes on unknown attributes of `<opml>` and `<outline>` are dropped; the local name and value are kept.
- Core elements parsed in the OPML 2.0 namespace (embedded OPML) are written without a namespace, as standalone OPML 2.0 requires.
- Unknown elements that are not `<outline>` inside `<body>` or `<outline>` are skipped.
- A lenient parse of a document missing `version` writes `version="2.0"`; malformed numeric/boolean values are emitted back in their preserved raw form.

## CLI

Build from the repository root: `blood build sangue.opml.cli.main -o .\sangue-opml.exe`

- `sangue-opml check [PATH]` — parses and prints `ok version=<v> outlines=<n>`; exits 1 with `line:col: error: message` on invalid input (stdin when PATH is omitted).
- `sangue-opml format [PATH]` — parses and writes the canonical document to stdout.
- `sangue-opml subscriptions [PATH]` — prints one `xmlUrl` per line for every `type="rss"` outline.
- `sangue-opml bench <PATH> <ITERATIONS>` — prints `parse_ns=... write_ns=... outlines=... bytes=...`.
- `--version`, `--help`.
- Exit codes: `0` success, `1` invalid input or I/O failure, `2` usage error.

```text
> .\sangue-opml.exe check subscriptionList.opml
ok version=2.0 outlines=13
> .\sangue-opml.exe subscriptions subscriptionList.opml
http://news.com.com/2547-1_3-0-5.xml
...
```

## Design and verification

The research record — OPML 2.0 spec notes, the review of [Rocket.Outline](https://github.com/dodyg/Rocket.Outline), the decisions on model, safety, performance, and security, and known limits — is in [docs/design.md](docs/design.md). The packaged agent skill is [.agents/skills/sangue-opml/SKILL.md](.agents/skills/sangue-opml/SKILL.md).

```powershell
blood check
blood lint
blood test
blood build sangue.opml.cli.main -o .\sangue-opml.exe
pwsh -File scripts\verify.ps1
```

`blood test` runs 69 unit tests covering parsing, strict mode, entity and DOCTYPE defenses, limits, error positions, escaping, writer sanitization, and round trips. The six example files published alongside the OPML 2.0 spec (including the ISO-8859-1 subscription list) parse and format idempotently.

## License

MIT. See [LICENSE](LICENSE).
