# sangue-opml design and research record

This document records the research behind `sangue-opml`, the decisions taken for safety, performance, features, and security, and the known limits.

## 1. Sources

- **OPML 2.0 specification:** <https://opml.org/spec2.opml> (the page is served as OPML in a `jstruct` object and rendered client-side) and its six linked examples: `subscriptionList.opml`, `states.opml`, `simpleScript.opml`, `placesLived.opml`, `directory.opml`, `category.opml`.
- **Rocket.Outline (Rocket.OPML 0.2.0):** <https://github.com/dodyg/Rocket.Outline> — the C#/.NET OPML client analysed in `src/OPML/`.
- **Blood house conventions:** `sangue-xml` (XML parser/writer, same author), `sangue-syndication` (RSS/Atom over `sangue-xml`), and `sangue-kdl`.
- **Blood 0.0.28** language rules from the `blood` skill (`skills/blood/SKILL.md`).

## 2. What OPML 2.0 requires

| Element | Rule |
|---|---|
| `<opml>` | Root; one required attribute `version`; required `<head>` and `<body>` children. `version` is `x.y`; may be `1.0` or `2.0`; a `1.1` file is treated as `1.0`. |
| `<head>` | Zero or more optional sub-elements, each at most once: `title`, `dateCreated`, `dateModified`, `ownerName`, `ownerEmail`, `ownerId`, `docs`, `expansionState`, `vertScrollState`, `windowTop`, `windowLeft`, `windowBottom`, `windowRight`. |
| `<body>` | One or more `<outline>` elements. |
| `<outline>` | Required attribute `text` ("a missing text attribute in any outline element is an error"); zero or more other attributes; zero or more nested `<outline>` elements; no repeated attributes. |
| Outline attributes | `type` (value is case-insensitive; `rss`, `link`, `include`, and extension types), `isComment` and `isBreakpoint` (`"true"`/`"false"`, default false), `created` (RFC 822 date), `category` (comma-separated slash-delimited RSS 2.0 categories), `description`, `htmlUrl`, `language`, `title`, `version` (feed format, e.g. `RSS`, `RSS1`, `RSS2` in real files), `xmlUrl`, `url`. For `type="rss"`, required: `type`, `text`, `xmlUrl`; optional: `description`, `htmlUrl`, `language`, `title`, `version`. For `type="link"` and `type="include"`, `url` is required. |
| Dates | RFC 822 date-time, with two- or four-character years (four preferred). The spec defines no changes-file format. |
| Extensions | Elements and attributes beyond the spec must be namespace-defined; "processors should ignore any attributes they do not understand". Real files from opml.org itself (for example `states.opml`) carry non-namespaced extra head elements (`description`, `ownerTwitterScreenName`, `urlUpdateSocket`, `lastCursor`). |
| Namespace | Core elements in an OPML 2.0 document are in no namespace for backward compatibility. The namespace URI `http://opml.org/spec2` is used when OPML is embedded in other XML formats. |
| Limits | "There are no documented limits" to outline counts, attributes, or attribute sizes — so a parser for untrusted input must impose its own. |
| XML details | XML 1.0; examples use an XML declaration (one uses ISO-8859-1 with a BOM); both self-closing and explicit empty tags appear; `text` may contain encoded HTML markup (double-escaped at the XML level). |

## 3. Review of Rocket.Outline

Rocket.Outline is a clean .NET record model (`OpmlDocument`, `Head`, `Body`, `Outline`, `OpmlUrl`, `Category`) with async APIs, an outline validator, diffing, include resolution, and navigation extensions. The good ideas carried into `sangue-opml`:

- A typed tree with optional fields and unknown outline attributes preserved for round trips.
- Lenient parsing by default, with stricter validation available.
- Small tree helpers (type lookup, flattening/depth, subscription helpers) and a validator-style strict mode.
- A CLI, samples, benchmarks, and real-world example testing.

The review also found gaps that shaped our design; these are the reasons for the choices below:

| Rocket.Outline behaviour (evidence) | `sangue-opml` choice |
|---|---|
| `MaxDepth` only adds a warning and parsing keeps recursing (`src/OPML/OpmlParser.cs:306`, `:558`), a stack-overflow risk on deep input. | `max_outline_depth` is enforced with `.LimitExceeded { limit: .Depth }` before recursing, and `sangue.xml` also caps XML depth. |
| Reader is UTF-8 only; other single-byte encodings are transcoded by hand and UTF-16/unknown encodings fail. | `parse_bytes` delegates to `sangue.xml`, which detects UTF-8, UTF-16 LE/BE, US-ASCII, and ISO-8859-1, strips BOMs, and normalizes line endings. |
| `text` is XML-decoded and then HTML-decoded, with `TextRaw` kept to repair the writer (`OpmlParser.cs:600-609`, `OpmlSerializer.cs:147`). | Attribute values stay XML-decoded only. HTML in `text` is data, not markup; `&amp;amp;` stays `&amp;`. |
| `expansionState` is explicitly ignored (`OpmlParser.cs:477`). | Parsed into `Head.expansion_state: Option<Vec<u32>>` and written back; malformed values are preserved as extra head elements in lenient mode. |
| Writer always emits `version="2.0"` (`OpmlDocument.cs:11`). | The model's `version` is preserved and written unchanged. |
| Dates are parsed into `DateTimeOffset` and re-formatted; unparseable dates are dropped with a warning. | Dates stay as the raw RFC 822 strings, so formatting and 2-digit years round-trip exactly. Strict mode does not parse dates. |
| Errors are diagnostics lists; XML exceptions can escape and positions are often unset; several declared validation codes are unimplemented. | One typed `Error` with a code, offset, 1-based line and column, and message; XML errors are mapped without losing position; parse fails only on real errors or limits. |
| Buffers the entire stream, `StreamOutlinesAsync` materialises everything first; `NamespaceAware` is unused. | DOM parse through `sangue.xml` (same memory model, documented) with allocation-light tree walking (`first_child`/`next_sibling`, no child-vector allocation), explicit namespace handling, and no misleading streaming API. |
| Include resolution performs network/file I/O with a partial SSRF guard. | No I/O in the library; `type="include"`/`link` are data only. A caller resolves URLs with its own policy. |
| Unknown attributes are kept in a dictionary; known-name lookup has case-sensitivity holes; namespaces are lost. | Unknown attributes are an ordered list of `{ name, value }`; unknown head elements keep prefix and namespace URI; the writer regenerates declarations and validates names. |

## 4. Model decisions

- **Namespace and naming:** package `sangue_opml`, namespace `sangue.opml`, entry points mirror `sangue-xml` and `sangue-syndication`: `parse`, `parse_bytes`, `parse_with`, `parse_bytes_with`, `write`, `write_with`, `Options`, `WriteOptions`, `Error`, `ErrorCode`.
- **`Outline.kind`** holds the `type` attribute (the word `type` is avoided as a field name); case-insensitive comparison lives in `Outline.type_is`, `is_rss`, `is_link`, `is_include`.
- **Booleans** are `Option<bool>`: `.None` when the attribute is absent, so the writer can preserve absence; accepted values are `true`/`false` trimmed and ASCII case-insensitive.
- **Numbers** in the head (`vertScrollState`, `windowTop/Left/Bottom/Right`) are `Option<i64>`, parsed with explicit overflow checks; head strings and dates are not trimmed except dates, which are trimmed.
- **`expansionState`:** comma-separated, whitespace tolerated, empty value is `.Some([])`, absent is `.None`.
- **Unknown data preservation:** `Document.attributes` and `Outline.attributes` preserve unknown attributes in order; `Head.extra` preserves unknown/extension head elements with `name`, text `value`, `prefix`, and `uri`. Duplicate known head sub-elements and malformed known head values are also placed in `Head.extra` in lenient mode so they are not lost.
- **Lenient versus strict:** default `strict: false` is a tolerant reader (missing `version` normalizes to `2.0`, missing `head` is empty, missing `text` becomes `""`, unknown core head elements go to `extra`, repeated known elements keep the first value and preserve the rest, malformed booleans/numbers are kept as raw attributes/elements). `strict: true` enforces the spec's required structure and the `rss`/`link`/`include` attribute requirements. `<body>` is always required; the root must always be `<opml>` (no namespace or the OPML 2.0 namespace).

## 5. Parse pipeline and errors

1. **Prolog DOCTYPE scan** (`prolog_has_doctype`, adapted from `sangue-syndication`): encoding-aware (UTF-8/ASCII/ISO-8859-1, UTF-16 LE/BE, BOMs) scan that skips whitespace, the XML declaration, PIs, and comments. On a match with `reject_doctype: true` the parse fails with `.DtdForbidden` before allocating an XML tree.
2. **`sangue.xml.parse_bytes_with(bytes, options.xml)`**: well-formedness, namespaces, internal DTD obligations, encodings, and XML-level limits. `sangue.xml.Error` is mapped:
   - encoding and invalid-char codes → `.Encoding { xml }`
   - `LimitExceeded { limit }` → `.LimitExceeded { limit: map(limit) }`
   - `EntityBudgetExceeded` → `.LimitExceeded { limit: .EntityExpansion }`
   - `ExternalEntityForbidden` / `ExternalEntityInAttribute` → `.ExternalEntity`
   - everything else → `.Xml { xml }`
3. **`skipped_entity_count() > 0`** → `.ExternalEntity` (external entity references are never accepted in content).
4. **Root check**: local name `opml` and namespace `""` or `http://opml.org/spec2`, otherwise `.NotOpml`.
5. **Root scan**: collect `<head>` and `<body>`; unknown core elements are strict errors, namespaced extensions are ignored. Missing `<body>` is always `.MissingBody`; missing `<head>` is strict-only.
6. **Head extraction**: known elements map to typed fields; each text value is capped by `max_field_bytes` as it is concatenated; extensions and malformed/duplicate values go to `extra` with prefix/URI.
7. **Outline extraction** (recursive): depth check, total count check, attribute-count check, field-size check per attribute; known attributes map to fields; unknown attributes are collected; malformed booleans stay in `attributes`; children recurse under the shared count.
8. **Errors carry position** from `doc.position(node)` (start of the element); pre-parse failures use offset 0, line 1, column 1.

`Error` codes: `.Encoding { xml }`, `.Xml { xml }`, `.ExternalEntity`, `.DtdForbidden`, `.NotOpml`, `.MissingVersion`, `.UnsupportedVersion`, `.MissingHead`, `.MissingBody`, `.EmptyBody`, `.DuplicateElement`, `.UnknownHeadElement`, `.UnexpectedElement`, `.MissingText`, `.MissingAttribute`, `.InvalidAttribute`, `.LimitExceeded { limit }`.

`LimitKind`: `InputBytes`, `Depth`, `Nodes`, `Attributes`, `NameBytes`, `TokenBytes`, `EntityDepth`, `EntityDeclarations`, `EntityExpansion`, `Outlines`, `OutlineAttributes`, `FieldBytes`.

## 6. Security choices

- **Layered limits:** the hardened `sangue.xml.Options` profile (8 MiB input, XML depth 128, 200,000 nodes, 128 attributes per element, 1 MiB tokens, no entity declarations, amplification 20, external entities forbidden) plus `sangue-opml`'s own `max_outline_depth`, `max_outlines`, `max_attributes_per_outline`, and `max_field_bytes`. Every limit failure is an ordinary `Error`.
- **No entity attack surface by default:** DOCTYPE rejected, no entity declarations permitted; if a trusted caller relaxes both, `sangue_xml` still enforces entity depth, activation, amplification, and expansion-byte budgets (tested with a billion-laughs document).
- **No external I/O:** external DTD/entity references are never fetched; `.Forbid` is the default and `skipped_entity_count()` is checked as a second line of defense for callers who change the XML policy.
- **No stack overflow from hostile nesting:** recursion is bounded by `max_outline_depth` before descending, and `sangue_xml` bounds XML depth.
- **Numeric parsing overflow-safe:** digit strings are length-capped, checked before multiplying, and compared against `u64`/`i64` bounds; malformed values never trap.
- **Writer hardening:** values are escaped (`&`, `<`, `>`, `"`, tab/LF/CR in attributes as character references, CR in text as `&#13;`), characters XML 1.0 forbids are dropped, extension element/attribute names must match a strict ASCII XML-name predicate (no colons, so no undeclared prefixes), reserved/duplicate names are skipped, and extension head element namespaces are regenerated with valid `xmlns`/`xmlns:prefix` declarations.

## 7. Performance choices

- One `sangue.xml` DOM parse; the OPML layer walks the tape with `first_child`/`next_sibling` loops (no `children()` vector allocations per node).
- Head text is accumulated into a single capacity-preallocated `str` and checked against `max_field_bytes` inside the loop, bounding work on oversized fields.
- Unknown attribute lookups use small linear scans over bounded lists; nothing is sorted or duplicated unnecessarily.
- The writer appends directly to one `str` buffer with a 1024-byte initial capacity; there is no intermediate tree.
- The CLI `bench` command parses the same byte slice repeatedly and black-boxes a checksum so the optimizer cannot discard work.

Indicative measurement on the development machine (Blood CLI `bench`, 50 iterations over the 2,617-byte `states.opml` example): `parse_ns=5,964,800`, `write_ns=926,600` — about 119 µs per parse and 19 µs per write. This is a sanity check, not a benchmark suite; Rocket.Outline's BenchmarkDotNet project was not run.

## 8. Verification

- `blood check`, `blood lint`, `blood test`: 69 tests pass (parser, strict mode, limits, DOCTYPE/entity/external defenses, encoding, error positions, escaping, writer sanitization, round trips, helpers).
- All six opml.org example files (`subscriptionList.opml` is ISO-8859-1 with a BOM) pass `sangue-opml check`; `format` output is idempotent and reparses; `subscriptions` lists 13 feed URLs for `subscriptionList.opml`.
- `scripts/verify.ps1` runs the gates, builds the CLI, smoke-tests it, and runs `bench` on a reference file when given.

## 9. Known limits and non-goals

- **DOM, not streaming:** `sangue-xml` builds an in-memory tape; very large documents are capped by `max_input_bytes` rather than streamed. This avoids the partial/broken streaming API Rocket.Outline exposes.
- **Dates are not parsed or validated:** they round-trip as raw RFC 822 strings; strict mode validates numeric head fields and expansion state but not date syntax.
- **Ignored XML constructs:** comments, PIs, CDATA boundaries, DOCTYPE and entity declarations are not preserved. Unknown non-`<outline>` elements inside `<body>`/`<outline>` are skipped.
- **Namespaces on unknown attributes** on `<opml>`/`<outline>` are reduced to local names; only head extension elements keep prefix and URI. Core elements parsed in the OPML 2.0 namespace are written without a namespace.
- **No include resolution or validation report API:** the library is pure (`caps: []`); `type="include"` and `link` are model data. Strict parsing is the validation mechanism; a diagnostic-list validator (as in Rocket.Outline) is not implemented.
- **Not canonical XML (C14N):** the writer has its own deterministic style (tabs, canonical order, self-closing empty elements).
