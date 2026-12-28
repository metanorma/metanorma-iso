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
- [x] Full ISO DOCX suite on the Moxml-read specs: 1564 examples, 0
      failures after the run (62 min); the 5 failures the run surfaced were
      spec-side Moxml differences, not converter regressions —
      `//w:tc[*[last()][not(self::w:p)]]` raises LocalJumpError in Moxml's
      XPath and a backslash inside an XPath string literal is mishandled
      (both filed to moxml/moxml-ruby; the assertions check the last cell
      element / filter the TOC field instructions in Ruby), `(//x)[2]/y`
      parenthesized paths are unsupported (second sectPr taken in Ruby),
      `Element#attributes` is a NodeSet of Attribute (not a name → attr
      hash), and the leptris HTML parser inserts the implied `<tbody>`
      (`./tr | ./tbody/tr`). The suite is the rice DOCX end-to-end run
      plus the structural, section-manager, table-note and TOC specs.
- [x] `Document::Committee`: the committee chain (`TC 34/SC 4/WG 4`: a
      subdivision's "full" identifier else each subdivision's own code,
      uniq'd) and the secretariat name, read once from the Relaton item and
      shared by the STS std-meta transformer, the DOCX document properties,
      the DOCX cover and the HTML cover facts (all four carried their own
      copy; three duplicated the chain when a committee contributor is listed
      twice — role `author` and `authorizer`). Spec:
      `spec/metanorma/iso/document/bibdata_readers_spec.rb`.
- [x] STS golden parity restored: recaptured `spec/sts/golden/*.sts.xml`
      from the current pipeline (`rake sts:golden:capture`) — the goldens
      now carry the model-built `<processing-meta>` (indented, no longer the
      one-line string injection), `<comm-ref>`/`<secretariat>` from
      `Document::Committee`, the document's own `<version>` (e.g.
      `2020-07-10`, no synthetic `1`), and the docidentifier text as the
      input carries it (guide: `ISO FDGuide 99999.2:2020`). The NISO STS
      1.2 XSD validation spec passes against the new output.
- [x] `Metanorma::Iso::I18n#load_yaml1` serves a language the ISO gem ships
      no pack for from the shared engine (es → "Alcance"): `super` resolved
      the pack tag through the overridden ISO-only `yaml_lang` (nil), so
      the base fell back to English; the shared tag is now resolved with
      the base implementation.
- [x] STS sibling parity manifest updated for the ISO tree (12 digests);
      the OIML sibling port and its half of the manifest are a follow-up
      PR in metanorma-oiml (no sibling checkout here).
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
- [x] OSD customXml stores built as models (`CustomXmlPayloads`: document
      management properties, form templates, content-type XSD subset,
      bibliography sources) serialized once at the package boundary;
      `CustomXmlItems` no longer builds XML through `Lutaml::Xml::Builder`.
      Spec: `custom_xml_items_spec.rb` (reads parts through Moxml).
- [x] Table footnotes keyed by the paragraph models' own `to_hash` (no
      `to_xml` in the key).
- [x] DOCX comment text read through `ModelUtils#collect_all_text` (no
      Nokogiri reparse).
- [x] DOCX collection bridge removed: `Adapter#convert_collection`, the
      `members:` kwarg and `Docx::Converter`'s hand-written init are gone;
      `convert_word` hands the presentation XML to `Processor#output(:doc)`
      → `Adapter#convert`.
- [x] STS `xml:lang` carried by the models: `ModelBuilder.standard` and
      `title_wrap` set `xml_lang`; the `fix_lang_attribute` string pass is
      deleted from `Sts.convert_inner`, `DocumentTransformer#transform_to_xml`
      and the processor `post_process`.
- [x] Spec helpers/support off Nokogiri: `spec/support/moxml_trees.rb`
      (`moxml_tree`/`moxml_html`), ISO boilerplate fixtures built and read
      through Moxml, DOCX/STS/isodoc support helpers converted; the DOCX
      suite reads the whole package through `moxml_tree`.
- [x] Full ISO DOCX suite: 1102 examples, 0 failures, 1 pending (107 min).
      RSS grew to ~9 GB over the run: the growth reproduces with bare
      `Leptris::XML::Document.parse` + GC (explicit `#free` is flat), filed
      leptris/leptris-ruby#778; moxml's Ruby 4.0 strong wrapper registry
      filed moxml/moxml-ruby#822 (PR #823 re-enables the weak registry on
      4.0). lutaml serialization of a prefixed element name with no prefix
      declaration filed lutaml/lutaml#1980.
- [x] lutaml 0.12.44 (the locked released gem) mis-parses a document with
      both `bibdata` and `presentation-metadata` ("undefined method
      'mappings_for' for Relaton::Bib::ItemData") and plain `cleanup_spec`
      fails under it; the same parse succeeds on the local lutaml branch
      (#1967/#1948). Core specs run against that worktree through a local
      bundle.
- [ ] Requires the lutaml guard fix (PR lutaml/lutaml#1948) to parse
      namespaced documents with model-bound Relaton attributes on released
      gems; the local devel Gemfile (`/Users/mulgogi/src/wt/lutaml-plan-memo`,
      branch `local/iso-combined`, 0.12.49) carries both #1967 and #1948.

## Remaining
- [ ] Legacy isodoc presentation-converter specs fail on the released
      metanorma 3.6.16 + lutaml 0.12.51 + moxml 0.6.79 bundle too (verified
      with a CI-simulating Gemfile; not caused by this branch):
      ConceptSpec markup (biblio-tag/formattedref), i18n Simplified Chinese
      (wave-dash glyph), inline eref/locality, `IsoDoc::Iso::Metadata`
      IsoXML draft shape, ref IsoXML bibliographies/non-home standards —
      the legacy pipeline scheduled for deletion below. `ConceptSpec
      "processes concept attributes"` was a malformed fixture tag
      (`</preferred<`): the Moxml recovery parse yields a nil root for it;
      fixed the fixture.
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
- [ ] No XML manipulation/creation anywhere in metanorma — remaining sites
      in the model-driven code:
      - DOCX: `MathConversion#stem_mathml` serializes the Mml model only for
        `Plurimath::Mathml::Parser` (string-only API — transitional until
        the DOCX consumes the document model's stem source + notation via
        `Plurimath::Math.parse`, or Plurimath takes an Mml model,
        plurimath/plurimath#782); `RoundTripCheck` / `MhtmlParity` read the
        produced package with Moxml (artifact QA, not model transformation
        — re-baseline on model content).
      - STS: the namespace declarations, `<processing-meta>` (built on the
        Standard via `ModelBuilder.processing_meta`), the term-entry xref
        `custom-type` and `xml:lang` are now model-level — the string
        passes are deleted (they need metanorma/sts-ruby#111's model
        additions, which the local devel bundle carries until 0.6.23 is
        released). NBSP typography is now applied in the text-building
        transformers (`NbspProcessor.process` in paragraph text, the
        rendered text extractor, section/figure/table/note labels, quote
        attribution, footnote paragraphs and the std-meta title/proj-id/
        ref strings) — the serialized-XML `apply_to_text` pass is
        deleted; golden parity holds. `ProvisionIndex.from_model` reads
        the rendered `<fmt-provision>` tables off the typed Root when the
        converted document is the presentation document (the usual
        convert path); only the sibling-file path (semantic input +
        presentation XML handed over as text) still streams the text with
        `Moxml::Reader` — an artifact read at the boundary, not a model
        transform. Remaining string work: `OutputSanitizer` belongs to the
        mnconvert leg (goes with the legacy pipeline); `Validator` runs
        XPath over the serialized artifact (boundary check);
        `coerce_html_input` round-trips a model through `to_xml` (the
        renderer's document-order walk needs `element_order`, which a
        built model lacks — probed: direct rendering loses mixed and
        repeated children).
        `MathmlBuilder` now passes the stem's `Mml::V3::Math` model
        straight through — the `<math xmlns=…>` stringify-and-reparse
        fallback is deleted.
      - Validation: `Rules::StemMath` serializes math for Plurimath (same
        boundary as DOCX); `ModelValidator` receives XML strings from the
        legacy pipeline (→ take the model).
      - Nokogiri: gone from ISO lib and spec (the XSD validation spec now
        validates through `Moxml::XSD::Schema#validate` — leptris XSD
        resolves the NISO STS include/import tree); core dropped the
        `nokogiri` dependency. `sts.gemspec` still declares nokogiri (its
        comment cites Moxml's nokogiri fallback adapter) — owner decision.
