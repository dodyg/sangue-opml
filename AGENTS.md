# Agent guide: sangue-opml

## What this repository is

- **Library package:** `sangue_opml` v0.1.0 at the repository root, namespace `sangue.opml`, `caps: []`, no FFI, no I/O.
- **XML dependency:** `sangue_xml`, vendored as the git submodule `vendor/sangue-xml` (branch `feat/xml-parser`) and listed in `workspace.blood`.
- **CLI member:** `cli/` (`sangue_opml.cli`, entry `sangue.opml.cli.main`) with `.Fs`, `.Env`, `.Stdio`; commands `check`, `format`, `subscriptions`, `bench`.
- **Example member:** `examples/` (`sangue_opml.examples`, entry `sangue.opml.examples.main`), `.Stdio` only.
- **Agent skill:** `.agents/skills/sangue-opml/SKILL.md` and `references/api.md`.
- **Design record:** `docs/design.md` (spec notes, Rocket.Outline review, decisions, security, limits).

## Use the library

Add both packages to the consuming `package.blood`:

```blood
Package {
    name: "my-app"
    deps: [
        Dep { name: "sangue_xml", source: .Path { path: "../sangue-xml" } }
        Dep { name: "sangue_opml", source: .Path { path: "../sangue-opml" } }
    ]
}
```

In this workspace `sangue_xml` resolves from `vendor/sangue-xml`, so the library manifest is just:

```blood
Package {
    name: "sangue_opml"
    version: "0.1.0"
    src: "."
    caps: []
    deps: [Dep { name: "sangue_xml" }]
}
```

### Parse and write

```blood
let doc: sangue.opml.Document = sangue.opml.parse(input)?      // UTF-8 text
let doc2: sangue.opml.Document = sangue.opml.parse_bytes(bytes)? // detects UTF-8/UTF-16/ASCII/ISO-8859-1
let out: str = sangue.opml.write(doc)                            // declaration + tabs
let compact: str = sangue.opml.write_with(doc, sangue.opml.WriteOptions { declaration: false, pretty: false })
```

- `parse_with(src, sangue.opml.Options { strict: true })` enforces required `version`, `head`, outline `text`, `rss`/`link`/`include` attributes, value formats, and no repeated head/body elements.
- Defaults are hardened: DOCTYPE rejected, external entities forbidden, no entity declarations, limits on outline depth/count/attributes/field size. Errors are `sangue.opml.Error` with `code`, `offset`, `line`, `column`, `message`.
- `doc.head` holds the 13 spec head fields plus `extra: Vec<HeadElement>` for unknown/extension head elements (with `prefix` and `uri`).
- `doc.body` is `Vec<Outline>`; each `Outline` has `text`, `kind` (the `type` attribute), optional `is_comment`, `is_breakpoint`, `created`, `category`, `description`, `xml_url`, `html_url`, `url`, `language`, `title`, `version`, plus `attributes` (unknown, ordered) and `children`.
- Helpers: `Outline.type_is(o, kind)`, `is_rss`, `is_link`, `is_include`, `Outline.categories(o)`, `Document.outline_count(d)`, `Document.rss_urls(d)`, constructors `Outline.new(text)`, `Head.empty()`, `Document.new()`.
- Values are XML-decoded only; `text` is not HTML-decoded. Dates are raw RFC 822 strings.

## Rules for changing this repository

- Keep the library at `caps: []`; no I/O, FFI, or new dependencies.
- Do not hand-roll XML parsing; use `sangue_xml`. Keep `vendor/sangue-xml` untouched.
- Every parse limit or security behavior you change needs a test in `parse_tests.blood`; writer escaping/naming needs a test in `write_tests.blood`.
- Match house style: `///` doc comments, `priv` helpers, `pub` API, `@derive(Eq, Show)` models, `Options` with defaults, `Error` implementing `std.Show`.
- Update `README.md`, `docs/design.md`, and the skill when the public API or limits change.

## Commands (Windows, Blood 0.0.29+)

```powershell
blood check
blood lint
blood test
blood build sangue.opml.cli.main -o .\sangue-opml.exe
blood build sangue.opml.examples.main -o .\sangue-opml-examples.exe
pwsh -File scripts\verify.ps1
```

Notes: `blood test` exits 2 when no test matches a filter. Under Blood 0.0.29, `blood lint` prints style advice (`default_boilerplate`, `forwarding_twin`, `str_to_bytes_forwarder`) for this library's intentional API forwarders (`parse`, `parse_with`, `write`, `is_rss`, `Options.default`, ...) and a few advices for the vendored `sangue-xml` source; `blood check`, `blood lint`, and `blood test` still exit 0. The repository's `.gitignore` excludes `.blood/` and built executables.
