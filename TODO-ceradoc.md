# TODO — ISO document builder (model-only architecture), metanorma-iso

Rules in force:
- Models only: no `to_*`/`from_*` of XML/HASH/YAML/JSON anywhere in the
  process; the single `document.to_xml` at the end is the only serialization.
- SSOT: one kind of model per kind of data. The bibliographic record is
  Relaton's ISO item (`Relaton::Iso::ItemData`), identifiers are Pubid models
  (`Relaton::Iso::Docidentifier` renders each identifier type); the ISO root
  holds it (`attribute :bibdata, ::Relaton::Iso::Bibdata`).
- No library names inside the Metanorma namespace: `Metanorma::Iso::Document::Builder`
  (+ `::Bibdata`), not `Metanorma::Iso::Ceradoc`.
- Library sources are read from `~/src/relaton/relaton`, `~/src/pubid/pubid`,
  `~/src/lutaml/lutaml`, `~/src/ceradoc/ceradoc` — never installed gems.

## Done (2026-12-25)
- [x] `lib/metanorma/iso/document/builder.rb`: `Metanorma::Iso::Document::Builder
      < Metanorma::Document::Builder` (ISO sections vocabulary, terms, annexes,
      references); `builder/bibdata.rb`: `Builder::Bibdata` builds the
      `Relaton::Iso::ItemData` from the document attributes (Pubid identifier
      rendered per identifier type, titles, status/stagename from the typed
      stage, contributors with committee subdivisions, copyright, dates,
      sources, keywords, relations, ICS, structured identifier; organization
      names from `Relaton.organization`).
- [x] `Metanorma::Iso::Document::Root#bibdata` typed `::Relaton::Iso::Bibdata`.
- [x] Consumers read the Relaton item: DOCX cover renderer, HTML renderer
      (cover facts computed from the item), DOCX document/core properties,
      OSD importer (`front_matter.rb` builds the Relaton item), abbreviation
      validation rule.
- [x] `Metanorma::Iso::Ceradoc` removed; `Metanorma::Iso` autoload updated.
- [x] Specs: `spec/metanorma/iso/document/builder_spec.rb` (Relaton model),
      cover renderer, document properties, OSD import, titles, model utils.

## Remaining
- [ ] Delete the legacy mirror models `lib/metanorma/iso/document/metadata/*`
      (IsoBibliographicItem, TitleCollection, ... now unreferenced by the
      root) together with their specs — SSOT leaves one model per data kind.
- [ ] Move the DOCX work out of the `isodoc` namespace
      (`IsoDoc::Iso::Docx::*` → `Metanorma::Iso::Docx::*`), then delete the
      `isodoc` namespace completely (legacy presentation-XML renderers,
      `IsoDoc::Iso::I18n` usage in cover/html renderers replaced by
      Metanorma's own i18n source).
- [ ] Delete the legacy adoc → semantic/presentation XML converter code
      (`Metanorma::Iso::Converter`, front*.rb, cleanup*.rb, legacy
      presentation-XML fixtures and round-trip specs).
- [ ] Legacy presentation-XML round-trip specs fail on the lutaml
      `model`-bound attribute path for out-of-namespace documents
      (`iso-standard` root): on the deletion path with the legacy pipeline.
- [ ] Title prefixes ("Part 1:" `title-part-prefix` titles) and other
      i18n-derived metadata are not yet built (legacy i18n lived in isodoc).
- [ ] Relation fetch for related documents (currently plain Relaton items),
      personal authors, organization logos/addresses, `horizontal`/`fast-track`
      parity review.
- [ ] Commit with explicit paths (no `git add -A`; exclude `Gemfile.devel*`,
      `coverage/`), push to PR branch `feat/ceradoc-metadata-front-end`
      (PR #2137); update the PR body via `--body-file`.
