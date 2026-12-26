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

## Done (2026-12-26)
- [x] Relaton readers for the serialized multi-entry bibliographic shapes
      (the machine value plus a localized display form): `Document::Doctype`
      (`code`), `Document::Stage` (`of` — the numeric code),
      `Document::Edition` (`display` — written edition or ordinal word);
      HTML renderer, DOCX cover/properties/bibdata text, STS transformer and
      validation state extractor read them. Spec:
      `spec/metanorma/iso/document/bibdata_readers_spec.rb`.
- [x] DOCX cover: committee identification takes a subdivision's "full"
      identifier for the whole chain; edition shows the written form or the
      ordinal word; middle title falls back past blank titles and blank
      document language to English, and reads short title type spellings
      (`intro`/`main` beside `title-intro`/`title-main`).
- [x] DOCX specs: relative fixture paths fixed after the move
      (`../../../fixtures`, `../../../examples`, `../../../../data`,
      `../../../../../TODO.docx`), `Metanorma::Iso.default_docx_template`,
      `metanorma` gem template lookup.
- [x] Validation rules: role description/code reads Relaton's `content`
      (`TechnicalCommitteeTypeRule`, `SubcommitteeTypeRule`, `SubpartIecRule`,
      `iec_publisher?`), `IsoBibliographicItem` location label kept.
- [x] STS: `SourceDocument#docidentifier` reads Relaton's `docidentifier`
      (was silently nil → front matter dropped).
- [x] DOCX adapter parse scope pinned to the leptris adapter
      (`ModelUtils#parse_model_with_ordering`), colophon nil-bibdata guard,
      `respond_to?` removed from docx renderers.
- [x] DOCX XML pre-pass removed (`PreParsePruner` deleted): number stems,
      rich monospace, inline cell examples and stem/fmt-stem twins are
      handled where the blocks render, from the model — `ModelUtils`
      carries the shared `block_children`/`ordered_block_children` walkers,
      `BoxWrapper#render_inline_content` renders inline-only content in
      order (notes, examples, term definitions), `Walker` skips a semantic
      amend twin presented by its `AmendPresentation`. `MathConversion`
      and the inline unit/math helpers read the Mml model (`Mml::V3`) and
      convert through Plurimath (`Mathml::Parser` → OMML); no XML strings
      or regexes in model transformation. Specs:
      `number_stem_pipeline_spec.rb`, `stem_twin_render_spec.rb`.
- [x] `Document::Language.code(bibdata, preferred:)`: Relaton has no
      "current" language marker, so the compile's language is threaded
      through the DOCX context (`Adapter.new(..., language:)`) into the
      bibdata text, custom properties, cover and middle title. The French
      rights-notice spec passes `language: "fr"`.
- [x] HTML: the base flavor (`iso`) resolves its theme directory;
      inline-header specs follow the engine's merged layout (title run into
      the head of the first paragraph); math in a title is pending on a
      Relaton mixed-content Title.
- [x] Content-type schema (customXml item 3) keeps its `xs:` elements in
      the XSD namespace: the builder's `current_element.namespace=` write
      lost the prefix (all descendants got the contentType default ns);
      the schema children are now created as `xs:element`/`xs:complexType`
      so the prefix resolves against the declared `xmlns:xs`.
- [x] Spec updates to the current contracts: `rice_docx_structural_fixes_spec`
      asserts the template's stale customXml parts are replaced by the four
      exported OSD stores (itemN/itemPropsN), the footnote style example
      gives `<fn>` a real `<p>` body (the model has no inline text on
      `FnElement`), `round_trip_check_spec` drops the uniword `lvlText`
      pending (fixed in uniword 1.7.21), `toc_hyperlinks_spec` fixture path
      (`../../../examples`).
- [x] LUTAML `PlanHydrator#plan_attr_rows` and `PlanSerializer#attr_row_names_for`
      memoized different shapes into the same plan key `:attr_row_names`
      (tuples vs name strings): after any serialize of a parsed model, the
      next parse of the same plan bound no attributes (lost `xref@target`,
      lost `mo@rspace` → thin-space OMML). Hydrator memo moved to
      `:hydrator_attr_rows`. PR lutaml/lutaml#1967; the devel Gemfile points
      at the worktree carrying it.
- [ ] Requires the lutaml guard fix (PR lutaml/lutaml#1948) to parse
      namespaced documents with model-bound Relaton attributes on released
      gems; the local devel Gemfile (`/Users/mulgogi/src/wt/lutaml-plan-memo`,
      branch `local/iso-combined`, 0.12.49) carries both #1967 and #1948.
- [ ] Known failures remaining in the widened suite: the full DOCX suite was
      at 18 failures before the above fixes (thin-space OMML, xref target,
      customXml schema, rice structural, footnote style, round_trip pending,
      toc_hyperlinks path); rerun pending after this batch.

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
