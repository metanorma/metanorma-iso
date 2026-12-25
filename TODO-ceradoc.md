# TODO — ISO document builder (model-only architecture), metanorma-iso

Rules in force:
- Models only: no `to_*`/`from_*` of XML/HASH/YAML/JSON anywhere in the
  process; the single `document.to_xml` at the end is the only serialization.
- SSOT: one kind of model per kind of data. The bibliographic record is
  Relaton's ISO item (`Relaton::Iso::ItemData`), identifiers are Pubid models
  (`Relaton::Iso::Docidentifier` renders each identifier type); the ISO root
  holds it (`attribute :bibdata, ::Relaton::Iso::Bibdata`).
- No library names inside the Metanorma namespace: `Metanorma::Iso::Document::Builder`
  (+ `::Bibdata`), `Metanorma::Iso::Docx::*`, not `Metanorma::Iso::Ceradoc`
  or `IsoDoc::Iso::*`.
- Library sources are read from `~/src/relaton/relaton`, `~/src/pubid/pubid`,
  `~/src/lutaml/lutaml`, `~/src/ceradoc/ceradoc` — never installed gems.

## Done (2026-12-25)
- [x] `lib/metanorma/iso/document/builder.rb`: `Metanorma::Iso::Document::Builder
      < Metanorma::Document::Builder` (ISO sections vocabulary, terms, annexes,
      references); `builder/bibdata.rb`: `Builder::Bibdata` builds the
      `Relaton::Iso::ItemData` from the document attributes (Pubid identifier
      rendered per identifier type, titles, status/stagename, contributors with
      committee subdivisions, copyright, dates, sources, keywords, relations,
      ICS, structured identifier; organization names from
      `Relaton.organization`).
- [x] `Metanorma::Iso::Document::Root#bibdata` typed `::Relaton::Iso::Bibdata`;
      the DOCX cover renderer, document/core properties, OSD importer, HTML
      renderer cover and the abbreviation rule read the Relaton item.
- [x] Legacy mirror metadata models deleted (`lib/metanorma/iso/document/metadata*`
      and their specs); the STS meta transformer, the title validation rules,
      the validation state extractor and tree traversal, the DOCX middle title
      renderer, bibdata text and amendment doctype read the Relaton item.
- [x] DOCX moved out of the `isodoc` namespace: `lib/metanorma/iso/docx/*`
      (`Metanorma::Iso::Docx::*`, `Metanorma::Iso::DocxTemplates`,
      `Metanorma::Iso::DocxStyleMapping`), specs under
      `spec/metanorma/iso/docx/`; the ISO i18n pack lives in
      `lib/metanorma/iso/i18n/` behind `Metanorma::Iso::I18n`.

## Remaining
- [ ] Delete the legacy adoc -> semantic/presentation XML converter code
      (`Metanorma::Iso::Converter`, `base.rb`, `front*.rb`, `cleanup*.rb`,
      `section.rb`, `validate.rb`, `log.rb`, `publisher_identity.rb`) and the
      whole `lib/isodoc/iso/*` legacy converter/XSL/HTML-asset tree with its
      legacy specs and fixtures. Gate: the model builder still uses the legacy
      converter's reference parser (`reference1code`, `biblio_cutoff`,
      `unfetchable_ref_code?`, `supply_ref_prefix`) through
      `Metanorma::Document::Builder::FlavorConverter`, and the compile pipeline
      drives outputs through the XML-string processor API; both need their
      model-driven replacements first (reference parsing with Relaton/Pubid;
      a model-only compile path carrying the document model to the outputs).
- [ ] `Metanorma::Iso::Processor` still wires the legacy isodoc
      Word/PDF/presentation/STS converters; reduce it to the model-driven
      outputs (HTML document engine, `Metanorma::Iso::Docx::Adapter`,
      `Metanorma::Iso::Sts`) once the compile path carries the model.
- [ ] `spec/metanorma/iso/html/renderer_front_matter_spec.rb:99` (flavor
      cover template) fails independently of the bibdata model (the theme's
      `cover_template` is not picked up) — check the theme loader.
- [ ] Legacy presentation-XML round-trip specs (legacy `iso-standard`
      namespace) hit the lutaml `model`-bound attribute bug on
      out-of-namespace documents; on the deletion path with the legacy pipeline.
- [ ] DOCX adapter input: `Metanorma::Iso::Docx::Adapter` still receives the
      legacy presentation XML (iso-standard namespace) from the processor,
      and parsing those documents now fails on the lutaml `model`-bound
      attribute path (namespace tracking calls `mappings_for` on the Relaton
      item). Fix in lutaml (guard the cast result) or feed the adapter the
      in-namespace document model; the integration specs that parse legacy
      presentation fixtures fail for this reason.
- [ ] Title prefixes ("Part 1:" `title-part-prefix` titles) and other
      i18n-derived metadata are not yet built by the ISO bibdata builder;
      relation fetch; personal authors; organization logos/addresses;
      `horizontal`/`fast-track` parity review.
- [ ] Commit with explicit paths (no `git add -A`; exclude `Gemfile.devel*`,
      `coverage/`), push to PR branch `feat/ceradoc-metadata-front-end`
      (PR #2137); update the PR body via `--body-file`.
