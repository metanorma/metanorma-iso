# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Tools

- Use `canon diff FILE1 FILE2` for semantic XML diffs. NEVER use `xmldiff` (it is broken — produces false structural diffs).
  Canon is at `/Users/mulgogi/.local/share/mise/installs/ruby/3.4.8/bin/canon`. See `~/src/lutaml/canon/README.adoc` for full options.
  Key flags: `--verbose` (detailed output), `--show-diffs normative` (only equivalence-affecting diffs),
  `--diff-algorithm semantic`, `--text-content normalize`, `--structural-whitespace ignore`.
- **NEVER use Python.** Use Ruby for all scripting, analysis, and validation tasks.

## Overview

metanorma-iso is a Ruby gem that processes Metanorma AsciiDoc documents following ISO International Standard templates. It generates XML, HTML (document engine), Word (.doc), PDF, and STS output formats. It builds on top of metanorma-standoc and isodoc.

## Spec Safety Rules

- **NEVER run `bundle exec rake` or `bundle exec rspec` (full suite).** The full test suite causes memory leaks that crash the machine (Killed: 9). No exceptions.
- **NEVER run multiple spec files in one session.** Run ONE targeted spec file at a time, then wait for the process to fully exit before running another.
- **ALWAYS run a single spec file with a specific line number when possible.** Example: `bundle exec rspec spec/metanorma/iso/docx/adapter_spec.rb:42`
- **NEVER run specs in parallel or in background tasks.** No `&` backgrounding, no multiple shell invocations.
- **If a spec process hangs or uses excessive memory, kill it immediately.** Do not let it run to completion.
- **For verification, prefer reading code over running specs.** Specs are for confirming a specific change works, not for broad exploration.

## Build and Test Commands

```bash
bundle install          # install dependencies
# ONLY run individual spec files — NEVER the full suite:
bundle exec rspec spec/metanorma/iso/docx/adapter_spec.rb:42     # single test by line number
bundle exec rspec spec/metanorma/iso/docx/adapter_spec.rb         # single file
bundle exec rubocop     # lint
```

Tests use VCR cassettes (in `spec/vcr_cassettes/`) for external HTTP interactions.

## Architecture

### Two-layer design: AsciiDoc parsing → Document rendering

**Layer 1: AsciiDoc → ISO XML** (`lib/metanorma/iso/`)
- `converter.rb` — Entry point. `Metanorma::Iso::Converter` extends `Standoc::Converter`, registered as the `:iso` backend
- `base.rb` — Output pipeline: generates `.xml`, then chains to presentation XML, HTML, Word, PDF converters
- `front.rb`, `front_id.rb`, `front_contributor.rb` — Metadata/bibliographic data extraction from AsciiDoc attributes (titles, stage, document ID via `pubid` gem)
- `cleanup.rb`, `cleanup_biblio.rb` — Post-processing of generated XML (footnote renumbering, ordered list cleanup, editorial group defaults, unpublished reference footnotes)
- `section.rb` — ISO-specific section parsing (scope, terms, patent notice)
- `validate.rb` + `validate_*.rb` — ISO-specific document validation (doctype, titles, section sequencing, cross-references, list formatting, style rules). Errors are logged via `log.rb` using keyed messages (ISO_1 through ISO_52)
- `processor.rb` — `Metanorma::Processor` subclass registering output formats (html, doc, pdf, sts, isosts, presentation)

**Layer 2: ISO XML → Rendered output** (`lib/isodoc/iso/`)
- `base_convert.rb` — Shared rendering mixins (examples, tables, figures, admonitions) used by the Word converters
- `word_convert.rb` — Word (.doc) output; `word_dis_convert.rb` handles distributed Word format
- `pdf_convert.rb` — PDF output
- `sts_convert.rb`, `isosts_convert.rb` — STS (ISO Standards Tag Set) XML output
- `presentation_xml_convert.rb` — Presentation XML (intermediate format); delegates to `presentation_*.rb` modules for bibdata, sections, terms, xrefs
- `xref.rb`, `xref_section.rb`, `xref_figure.rb` — Cross-reference generation
- `metadata.rb` — Document metadata extraction for rendering
- `i18n.rb` + `i18n-*.yaml` — Internationalization (en, fr, ru, de, ja, zh-Hans)
- `init.rb` — Factory methods for metadata, xref, i18n, and bib renderer instances

### Supporting modules
- `lib/metanorma/requirements/` — Requirements processing (modspec type)
- `lib/relaton/render/` — Bibliographic reference rendering with ISO-specific formatting and selective capitalization
- `lib/html2doc/lists.rb` — HTML-to-Word list conversion helper

### Document model ownership

The document model is split across three gems, each owning its own layer:

```
metanorma-document  → Metanorma::Document (components), Metanorma::BasicDocument
metanorma-standoc   → Metanorma::StandardDocument (generic standard document)
metanorma-iso       → Metanorma::IsoDocument (ISO-specific extensions)
```

`Metanorma::IsoDocument` (Root, Sections, Metadata, Terms, Blocks, Boilerplate under `lib/metanorma/iso_document/`) is **canonical to this repository** — it lives here, not in metanorma-document. Flavor gems iterate on their own document model without waiting for upstream releases. Same pattern as metanorma-oiml owning its own document Root.

- `lib/metanorma/iso_document.rb` is the entry point: it requires `metanorma/document`, declares all autoloads with absolute `#{__dir__}` paths, and calls `Metanorma::Registers::Setup.setup_iso_register`.
- This gem's `lib/` precedes metanorma-document's `lib/` in `$LOAD_PATH`. metanorma-document still ships its own (older) IsoDocument tree for backwards compatibility — it is shadowed by this gem's canonical copy at runtime.
- Base classes (`Metanorma::StandardDocument`, `Metanorma::BasicDocument`, `Metanorma::Document::Components`) come from the metanorma-document gem at **released 0.4.0** (gemspec `~> 0.4.0`). That chain requires pubid 2.0.0.pre.alpha + relaton-bib 2.2.0.pre; the pubid-2 migration of the converter is DONE (see "pubid 2 migration" below).
- **Planned cleanup** (tracked in TODO.validate/): StandardDocument moves to metanorma-standoc, and metanorma-document shrinks to Document components only. IsoDocument disappears from metanorma-document entirely once StandardDocument lands in metanorma-standoc. Each step is a separate PR.
- Notable model changes vs the old 0.2.6 gem: `RawParagraph` removed (terms `<p>` parses directly into `ParagraphBlock`), `AmendContentBlock`/`Boilerplate`/`AnnotationContainer` are structured (no raw `content` string), several attributes went string→boolean (`docidentifier/@primary`, `references/@normative`, `clause/@inline_header` — compare with `.to_s == "true"` in code), and 0.4.0's `IsoPreface` no longer inherits `StandardDocument::Preface` (no `acknowledgements`/`executivesummary` mappings — guard consumers with `class.attributes.key?`).

### pubid 2 migration (pubid 2.0.0.pre.alpha)
pubid 2 is a rewrite: flavor modules with typed-component models, no `Identifier.create`, no universal `Registry.parse`, no `Pubid::Core::Errors`. Key API used here (`lib/metanorma/iso/front_id.rb`):
- Construction: flavor classes, e.g. `Pubid::Iso::Identifiers::InternationalStandard.new(number:, part:, date:, publisher:, copublishers:, languages:, typed_stage:)`. Type class via `Pubid::Iso.locate_type(code)`; typed stage via `Pubid::Iso.all_typed_stages.find { harmonized_stages.include?(code) && type_code == tc }` (60.60 = published: abbr "IS"/"TR"/...; visible abbreviation is the FIRST NON-EMPTY variant, e.g. published IS is `["", "IS"]`).
- Rendering: `id.to_s` (typed stages always shown; language form comes from the Language component's `original_code` — single char "E" for ref_num_short, ISO code "en" for ref_num_long); `id.to_urn` (2.x URN grammar: stage ABBR like `WD.3`/`FDIS`/`FDTS`, published stages omitted, versions as `v1.3`, explicit `:en`).
- `id.stage` is COMPUTED from `typed_stage` (`typed_stage.to_stage`) — never assign it.
- Errors: `Parslet::ParseFailed` (+ `ArgumentError` for over-long input); the 1.x `Pubid::Core::Errors` hierarchy is gone. Illegal stage codes must be raised explicitly (ISO_9 warning depends on it).
- CEN: `Pubid::CenCenelec` (e.g. `Identifiers::EuropeanNorm`, `AdoptedEuropeanNorm` with `adopted_identifier`).
- Known upstream gaps: pubid 2's grammar rejects the undated `:--` form (isodoc's `std_docid_semantic` regex-fallback covers annotation for those); `Pubid::Iso::Parser::ParseError` and `Pubid::Errors::ParseError` are referenced but not defined in pubid 2.0.0.pre.alpha.8.

### RNG Schemas
`lib/metanorma/iso/*.rng` — RelaxNG schemas for validating ISO XML. `isostandard-compile.rng` is the main schema; `isostandard-amd.rng` is used for amendments/technical corrigenda.

### Templates
- `lib/metanorma/iso/boilerplate*.adoc` — Boilerplate text (en, fr, ru) injected into documents
- `lib/isodoc/iso/html/` — HTML/SCSS templates and stylesheets for rendering

## DOCX Debugging Rules

- **The ZIP packaging is NEVER the problem.** The rubyzip output is proven correct (resaving a working DOCX through rubyzip produces a working DOCX). NEVER debug, investigate, or modify ZIP format code (zip_packager.rb, compression methods, ZIP version, Zip64, entry ordering). The bug is ALWAYS in the XML content.
- **NEVER use "shell swapping" or "part swapping" tests.** Replacing one DOCX file's XML parts with another's never fixes anything — the supporting files (styles, numbering, settings) are cross-referenced and must be consistent. Instead, audit and fix the actual XML content that the adapter generates.
- When a DOCX won't open, the bug is in the XML content, not the ZIP packaging. Audit the XML schemas, cross-references, and structural validity.
- Use `canon diff` or `uniword diff compare` to compare against the Word-repaired output (`*-repaired.docx`). The repaired file shows what Word considers correct.
- Compare against the known-working output (`data/iso-rice-sample-output.docx`) to find regressions.
- **NEVER run `bundle exec ruby` scripts that load the rice presentation XML model in background tasks.** Parsing the large XML causes memory exhaustion and process kills (Killed: 9). Use small targeted scripts or read the XML file directly instead.

## Key Patterns

- The converter class hierarchy is: `Standoc::Converter` → `Metanorma::Iso::Converter` (in `converter.rb` + `base.rb`). Validation and cleanup are in separate subclass modules (`Validate`, `Cleanup`) that extend their Standoc counterparts.
- ISO XML root tag is `iso-standard` with namespace `https://www.metanorma.org/ns/iso`.
- Document types: `international-standard`, `technical-specification`, `technical-report`, `publicly-available-specification`, `international-workshop-agreement`, `guide`, `amendment`, `technical-corrigendum`, `committee-document`, `addendum`, `recommendation`.
- Document schemes (1951, 1972, 1979, 1987, 1989, 2012, 2013, 2024) affect rendering rules; default is 2024.
- Amendments and technical corrigenda (`@amd`) skip many validations and have different processing paths.
- Vocabulary documents (`@vocab`, set via `docsubtype == "vocabulary"`) also have special handling.
- The `Gemfile.devel` file can override gem sources for local development (e.g., pointing to a local branch of isodoc).

## ABSOLUTE RULE: the legacy isodoc HTML and Word (DOC/MHTML) stacks are FROZEN

`html_engine: :document` is the HTML engine (metanorma-document HTML renderer via `output_html` in `lib/metanorma/iso/processor.rb`). New HTML work goes to the renderer in metanorma-document (the ISO flavor HTML renderer) — never to isodoc.

The legacy isodoc HTML generation (`lib/isodoc/html_convert.rb`, `lib/isodoc/html_function*`, `lib/isodoc/function/*` mixins; `lib/isodoc/iso/html/*` assets) and the legacy Word generation (`IsoDoc::Iso::WordConvert`, `lib/isodoc/word_convert.rb`, `lib/isodoc/word_function*`) are kept ONLY as the reference side of the old-vs-new parity comparison (B5, metanorma/ci#507). They are FROZEN: no feature, no behaviour fix, no spec change. They are deleted under B6 (metanorma/metanorma#1545) after the parity sign-off.

`IsoDoc::Iso::WordConvert` (the `doc` output) is NOT DOCX — it produces the legacy `.doc` MHTML. The DOCX output is `Metanorma::Iso::Docx::Adapter` (`lib/metanorma/iso/docx/`, Uniword).

PDF/XSLT (`*.xsl`, `pdf_convert.rb`, PDF specs) is Intelligent2013's lane — do not edit.

New features (e.g. untitled clauses: metanorma/metanorma#1482) are implemented in the new engines only — HTML: the document HTML renderer; DOCX: `Metanorma::Iso::Docx::Adapter`; PDF: Intelligent2013.

See metanorma/metanorma#1752.
