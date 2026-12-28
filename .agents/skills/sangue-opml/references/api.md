# sangue-opml API reference

Namespace: `sangue.opml`. Package: `sangue_opml` (root of the repository), `caps: []`, version `0.1.0`. Dependency: `sangue_xml` (namespace `sangue.xml`).

## Entry points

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

## Constants

```blood
pub const NS_OPML: str = "http://opml.org/spec2"
```

## Model

```blood
@derive(Eq, Show)
pub struct Attribute { pub name: str, pub value: str }

@derive(Eq, Show)
pub struct HeadElement {
    pub name: str
    pub value: str
    pub prefix: str = ""
    pub uri: str = ""
}

@derive(Eq, Show)
pub struct Head {
    pub title: Option<str> = .None
    pub date_created: Option<str> = .None
    pub date_modified: Option<str> = .None
    pub owner_name: Option<str> = .None
    pub owner_email: Option<str> = .None
    pub owner_id: Option<str> = .None
    pub docs: Option<str> = .None
    pub expansion_state: Option<Vec<u32>> = .None
    pub vert_scroll_state: Option<i64> = .None
    pub window_top: Option<i64> = .None
    pub window_left: Option<i64> = .None
    pub window_bottom: Option<i64> = .None
    pub window_right: Option<i64> = .None
    pub extra: Vec<HeadElement> = []
}

@derive(Eq, Show)
pub struct Outline {
    pub text: str
    pub kind: Option<str> = .None
    pub is_comment: Option<bool> = .None
    pub is_breakpoint: Option<bool> = .None
    pub created: Option<str> = .None
    pub category: Option<str> = .None
    pub description: Option<str> = .None
    pub xml_url: Option<str> = .None
    pub html_url: Option<str> = .None
    pub url: Option<str> = .None
    pub language: Option<str> = .None
    pub title: Option<str> = .None
    pub version: Option<str> = .None
    pub attributes: Vec<Attribute> = []
    pub children: Vec<Outline> = []
}

@derive(Eq, Show)
pub struct Document {
    pub version: str = "2.0"
    pub head: Head = Head {}
    pub body: Vec<Outline> = []
    pub attributes: Vec<Attribute> = []
}
```

Constructors: `Outline.new(text)`, `Head.empty()`, `Document.new()`.

## Outline helpers

```blood
pub fn Outline.type_is(o: Outline, kind: str) -> bool
pub fn Outline.is_rss(o: Outline) -> bool
pub fn Outline.is_link(o: Outline) -> bool
pub fn Outline.is_include(o: Outline) -> bool
pub fn Outline.categories(o: Outline) -> Vec<str>
```

## Document helpers

```blood
pub fn Document.outline_count(d: Document) -> u64
pub fn Document.rss_urls(d: Document) -> Vec<str>
```

## Options

```blood
pub struct Options {
    pub xml: sangue.xml.Options = sangue.xml.Options {
        max_input_bytes: 8_388_608u32
        max_depth: 128u32
        max_nodes: 200_000u32
        max_attributes_per_element: 128u32
        max_name_bytes: 256u32
        max_token_bytes: 1_048_576u32
        max_entity_depth: 8u32
        max_entity_declarations: 0u32
        entity_activation_bytes: 262_144u32
        entity_max_amplification: 20u32
        max_entity_expansion_bytes: 16_777_216u32
        external_entities: sangue.xml.ExternalEntities.Forbid
    }
    pub max_outline_depth: u32 = 128
    pub max_outlines: u32 = 200_000
    pub max_attributes_per_outline: u32 = 128
    pub max_field_bytes: u32 = 1_048_576
    pub reject_doctype: bool = true
    pub strict: bool = false
}

@derive(Copy)
pub struct WriteOptions {
    pub declaration: bool = true
    pub pretty: bool = true
}
```

## Errors

```blood
@repr(u8) @derive(Copy, Eq, Show)
pub enum LimitKind {
    InputBytes, Depth, Nodes, Attributes, NameBytes, TokenBytes,
    EntityDepth, EntityDeclarations, EntityExpansion,
    Outlines, OutlineAttributes, FieldBytes
}

@derive(Copy, Eq, Show)
pub enum ErrorCode {
    Encoding { xml: sangue.xml.ErrorCode }
    Xml { xml: sangue.xml.ErrorCode }
    ExternalEntity
    DtdForbidden
    NotOpml
    MissingVersion
    UnsupportedVersion
    MissingHead
    MissingBody
    EmptyBody
    DuplicateElement
    UnknownHeadElement
    UnexpectedElement
    MissingText
    MissingAttribute
    InvalidAttribute
    LimitExceeded { limit: LimitKind }
}

@derive(Eq)
pub struct Error {
    pub code: ErrorCode
    pub offset: u64
    pub line: u64
    pub column: u64
    pub message: str
}

impl std.Show for Error   // "line L, column C: message"
```

Strict-mode checks: `version` present and one of `1.0`, `1.1`, `2.0`; `<head>` present; `<body>` has at least one outline; no repeated `<head>`, `<body>`, or head sub-element; no unknown non-namespaced head element; no unexpected core elements in `<opml>`, `<body>`, `<outline>`; outline has `text`; `type="rss"` requires `xmlUrl`; `type="link"`/`"include"` require `url`; booleans are `true`/`false`; numeric head values are integers; `expansionState` is a comma-separated list of unsigned integers.

## Behavior notes

- `parse` treats input as UTF-8 text; `parse_bytes` detects UTF-8, UTF-16 LE/BE, US-ASCII, ISO-8859-1, strips a BOM, normalizes CRLF/CR.
- Root must be `<opml>` in no namespace or `http://opml.org/spec2`.
- Core elements accept no namespace or the OPML 2.0 namespace.
- Lenient mode normalizes missing `version` to `2.0`, tolerates missing `head`, missing `text` (as `""`), empty `body`, unknown non-namespaced head elements, repeated head/body/head sub-elements (first known value wins, rest preserved in `extra`), and malformed booleans/numbers/expansion states (preserved in `attributes`/`extra`).
- Unknown attributes are kept in document order with local names (namespace prefixes dropped); extension head elements keep prefix and URI.
- Writer: UTF-8, optional XML declaration, tabs when `pretty`, canonical order, self-closing empty elements, values escaped (CR in text as `&#13;`; tab/LF/CR in attributes as `&#9;`/`&#10;`/`&#13;`), characters XML 1.0 forbids dropped, invalid/reserved/duplicate extension names skipped, namespace declarations regenerated for extension head elements.
- Not preserved: comments, PIs, CDATA boundaries, DOCTYPE/entity declarations, original encoding, prefixes of unknown attributes on `<opml>`/`<outline>`, unknown non-outline elements inside `<body>`/`<outline>`.

## CLI

```powershell
blood build sangue.opml.cli.main -o .\sangue-opml.exe
.\sangue-opml.exe check [PATH]          # ok version=<v> outlines=<n>; exit 1 + line:col: error
.\sangue-opml.exe format [PATH]         # canonical OPML to stdout
.\sangue-opml.exe subscriptions [PATH]  # one xmlUrl per rss outline
.\sangue-opml.exe bench <PATH> <ITERATIONS>
.\sangue-opml.exe --version | --help
```

Exit codes: `0` success, `1` invalid input or I/O failure, `2` usage error. Stdin is read when PATH is omitted (except `bench`).
