# DOCX content measurement, ISO adapter, before and after the fixes of #2112-#2117

**These numbers come from a different document set than the 2026-12-23
measurement** (DOCX-RESULTS.md: 14 ISO and 10 OGC private documents; its LIST
file was not found). They cannot be compared with those numbers. They only
compare the adapter before and after the fixes, on one fixed set.

- Before: the four adapter files the fixes changed (`preface_renderer.rb`,
  `renderers/figure_renderer.rb`, `renderers/references_renderer.rb`,
  `sourcecode_renderer.rb`) as at `7a1861ade340`, loaded ahead of the working
  copy with `BASE_LIB` (`git diff --stat 7a1861ad HEAD -- lib` shows these four
  files only). The run printed that it loaded the base copy.
- After: this branch, main `3d577309` (includes #2112-#2117), plus the two
  fixes of "Fixed here".
- Content check: `script/docx_content_check.rb` from metanorma/metanorma lane
  1995-03 for the "before" run (no longer on disk) and 1995-04 for the "after"
  run (the one DOCX-RESULTS is said to come from is not on file).
- Adapter: `Metanorma::Iso::Docx::Adapter.new(template: :dis)`, as `docx.rb`.

## Document set (`LIST.tsv`, 18 documents, ISO adapter only)

16 presentation XMLs committed in this repo (`spec/fixtures/samples/*`,
`spec/fixtures/iso/*`, `spec/examples/rice.presentation.xml`,
`spec/fixtures/docx_parity`) and the two ISO directives (part 1, part 2) built
with `build.rb` from the local mn-samples-iso checkout (`sources.tsv`).

- The local mn-samples-iso is **old**; `git clone` and `gh repo clone` of the
  latest were refused in this lane. The two directives rows therefore use old
  sources. Build them again from the latest mn-samples-iso if you want the
  newest.
- `directives-part1-consolidated` (SystemExit in the build) and the sample PAS
  (NoMethodError `<<` for nil) did not build and are not in the set. The
  PAS fixture of the repo is in.
- **No OGC documents**: no public OGC sources were found, the 10 OGC rows are
  not measured.
- Images are not found next to the XML (relative paths), the same on both sides.

## Result

Two comparisons on the same 18 documents, `missing before -> after / expected`:

- **#2112-#2117** (before = the four adapter files at `7a1861ad`, after = this
  branch before the two fixes below; run `out2-before` and `out2-after`):
  identical on every document.
- **This branch with the two fixes of this PR's QA round** (after = `out3-after`):
  the genuine losses this report found are fixed, see "Fixed here".

One row per element kind. The checker has one `paragraphs` type; `rows.rb`
splits it by the element each missing id names in the presentation XML
(`rows.tsv`; every id, its element kind and the DOCX style that holds its text
are in `missing.tsv`, in git). Expected comes from the checker's own blocks, so
the paragraph rows add up to its 3615. The "before" column is the state before
#2112-#2117 (`out2-before`); "after" is the current branch (`out3-after`).

| row | missing before -> after | expected |
|---|---|---|
| headings | 237 -> 237 | 812 |
| paragraphs (plain `<p>`, incl. formula-key `dd`) | 84 -> 78 | 2316 |
| paragraphs inside amendment `quote` | 43 -> 43 | 124 |
| list items | 8 -> 8 | 606 |
| notes | 12 -> 12 | 25 |
| examples | 10 -> 10 | 212 |
| admonitions | 0 -> 0 | 12 |
| definition-list terms (`dt`) | 6 -> 6 | 45 |
| bibliography entries | 0 -> 0 | 190 |
| code (`sourcecode`) | 0 -> 0 | 6 |
| term sources | 0 -> 0 | 79 |
| tables / table rows / table cells | 0 / 0 / 0 -> 0 / 0 / 0 | 48 / 458 / 1538 |
| figures | 8 -> 8 | 72 |
| images | 8 -> 8 | 72 |
| footnotes | 0 -> 0 | 30 |
| formulas | 0 -> 0 | 26 |
| math (ids named after: 9 in examples, 2 in paragraphs; shortfall 8) | 29 -> 11 | 376 |

Captions are not a type of the checker: a figure's caption is the key that
matches the figure, so a lost caption shows as a figure row, not as its own
row. There is no caption row to report.

Per document, after, by row, all rows with a loss. Doc index = the `LIST.tsv`
first column:

```
is-en, is-dis, is-wd, iso-is-en, iso-is-dis, rice-example
                     headings:20/47  paragraphs:5 (formula-key `dd`)  notes:1 (figure note)
amd-damd, amd-final, amd-wd
                     headings:1/12  paragraphs:10  quotes:10  notes:1  figures:2  images:2  (of 4)
amd-fdamd            headings:1/13  paragraphs:12  quotes:13  notes:1  figures:2  images:2  (of 4)
guide                headings:4/16  paragraphs:6  definition-list terms:6
technical-specification, technical-report, iwa, pas   headings:4/14
directives-part2     headings:60/244  list items:8  examples:10  notes:1  math:11 ids, shortfall 8 (examples 9, paragraphs 2)
directives-part1     headings:33/163  notes:1
docx-parity          none
```

Each run writes `<doc>.json` with the ids (kept out of git; run again).

## Fixed here

Two genuine content losses were found by the split and are fixed in this PR,
each with a spec that failed first:

1. **Figure-key footnote** (is-en, is-dis, is-wd, iso-is-en, iso-is-dis,
   rice-example: 1 paragraph and 1 math each). The presentation stage moves a
   figure footnote into the key: a `dd` holding a `<fmt-fn-body>`. The key
   renderer drew that `dd` as one empty paragraph. `DefinitionListRenderer`
   now draws the paragraphs of the footnote body
   (`figure_renderer_spec.rb`, "keeps the footnote body of a figure key").
   Measured on is-en: paragraphs missing ids 7 -> 6, math 30/31 -> 31/31.
2. **Formula key inside a table cell** (directives-part2: 3 formulas, 15 math,
   9 `dd`). A table cell had no handler for a formula, so the cell kept the
   equation and dropped its "where" key: "is the statistical value for the
   system i", "is energy" were in no DOCX paragraph. `TableCellElement::
   FormulaHandler` now renders the key's definition list after the equation,
   and a cell that holds only a formula takes the block path
   (`table_gaps_spec.rb`, "with a formula and its where-key inside a cell").
   Measured on directives-part2: math shortfall 23 -> 8, ids 13 -> 11.

Effect of the two fixes (`out2-after` -> `out3-after`): paragraphs 163 -> 157,
math 29 -> 11, nothing else moves. #2112-#2117 changed no row on this set (see
the first point below).

## What the numbers say

1. **#2112-#2117 are not exercised by this set, so it neither proves nor
   disproves them.** Hand check of the gaps those fixes target, in the
   presentation XML of the set: no figure key `dl` in a figure, no preface
   `abstract`, no references section with a table, no sourcecode caption and no
   sourcecode footnote (searched with grep). Those fixes are covered by their
   own specs (#2113-#2117), not by this run. The set was accepted as it is (the
   2026-12-23 set is not on file). The two fixes above *are* exercised by it.
2. **Cause of every remaining loss, row by row.** Method: `classify.rb` looks
   each missing id up in the presentation XML, then looks for that element's
   text in the DOCX (exact paragraph, else part of a longer paragraph, else
   none; a heading without its number, a heading style first) and prints the
   DOCX style found (`missing.tsv`, last column). After the two fixes no
   remaining loss is a text that the DOCX lacks: each is in the DOCX and is
   counted as missing by the checker, for the cause given.

   | row (missing) | docs | text in the DOCX? | cause |
   |---|---|---|---|
   | headings (237) | 17 docs: is-en, is-dis, is-wd, iso-is-en, iso-is-dis, rice-example 20 each; directives-part2 60; directives-part1 33; guide, technical-specification, technical-report, iwa, pas 4 each; amd-* 1 each | yes, all 237 | 208: Word numbers headings from the style (`numPr` in Heading1-4, a2-a4, ANNEX, checked in `styles.xml`), so the DOCX text is "Determination" where the presentation has "6.5.1 Determination". All 208 have a word overlap below the checker's 0.5 pairing threshold (computed: `.scratch/share.rb`, 208 of 208 below 0.5). 27: "Contents" (13) and "COPYRIGHT PROTECTED DOCUMENT" (14) are in the DOCX under the zzContents / zzCopyright styles, which the checker reads as paragraphs, not headings. 2: the licence-statement title "Warning for WDs and CDs" (is-wd, amd-wd) is in the DOCX under the Notice style, also not a heading |
   | paragraphs (78) | amd-* 42; is-*, rice-example 5 each (30); guide 6 | yes, all 78 | amd-*: amendment content is in the presentation XML twice (`amend/newcontent`, which the checker does not skip, and its rendered copy); the DOCX has it once (damd: the text occurs 2 times in the XML, 1 time in the DOCX). is-*, rice-example, guide (36: 5 formula-key `dd` in each of the 6 formula documents, 6 `dd` of the symbols `dl` in guide): the adapter draws them in a table (formula_dl and the symbols table, by design); the checker counts them as body paragraphs in the presentation XML but does not read paragraphs inside a `w:tbl` on the DOCX side (`Docx#walk` stops at `tbl`). Checked: the text is in a paragraph inside a table in is-en and guide |
   | amendment quotes (43) | amd-damd 10, amd-final 10, amd-wd 10, amd-fdamd 13 | yes, all 43 | same double count of `amend` for 39; 1 per document (4) is the replacement Annex title paragraph "Annex E (normative) Recommendations ..." which the DOCX has as the Heading2 title paragraph, without the generated "Annex E (normative)" label |
   | list items (8) | directives-part2 (items of a `quote/ul`: "ISO Online browsing platform: available at ...", "IEC Electropedia: available at ...", 4 times each) | yes, partial | the DOCX paragraph ends with the link URL ("available at https://...") that the checker leaves out of the presentation text (`link` is skipped), so the texts differ |
   | notes (12) | amd-* 1 each (4); is-*, rice-example 1 each (6); directives-part2 1; directives-part1 1 | yes | amd-*: same double count. is-*, rice-example (6) and directives-part2 (1): the figure note. The adapter draws figure notes before the key (`FigureRenderer#render`: notes, then key; the #2115 spec asserts "after the notes"), the presentation XML has the key first, so the note is in a different gap: checked on is-en (key paragraphs at DOCX blocks 272-276, the note paragraph before them), the note text itself is in the DOCX as Figurenote with its "NOTE" label. directives-part1 (1): the DOCX note carries link URLs the checker leaves out (same as list items) |
   | examples (10) | directives-part2 | yes | 7 are math-only paragraphs: no text to digest, so the checker cannot pair them (`likeness` is 0 without words); their math is in the DOCX as oMath inside the "EXAMPLE n" paragraphs (checked for EXAMPLE 3-8). 3 have the "EXAMPLE n" label in the same DOCX paragraph |
   | definition-list terms (6) | guide | yes (Tablebody 5, TermsAdmitted 1) | the symbols `dl` is a table in the DOCX (see paragraphs). Checked: "Climate Change Mitigation" is inside a table |
   | figures (8) and images (8) | amd-damd, amd-final, amd-wd, amd-fdamd 2 each | yes (caption Figuretitle, key KeyText) | the two figures are in the presentation XML twice (`amend/newcontent` and the rendered copy; damd lines 229-270), the DOCX has them once: expected 4, found 2 |
   | math (11 ids, shortfall 8) | directives-part2 | yes, as text | 8 inline stems that hold only an operator (×, ±, ⋅, /) are drawn as a plain text run, not as an OMML object; the checker counts OMML only. Checked for ×: "Slotted pan screw ISO 1580-M5 × 20-4,8" is one text run. The other 3 ids are the examples that carry them |

   Summary: of the 445 counted losses (237 + 163 + 8 + 8 + 29) the two genuine
   content losses found were fixed (12 + 6 counted). What remains is the
   checker's own counting: a number in a list-numbered heading, a label or a
   link URL in the same paragraph, a table read as no paragraph, `amend`
   content counted twice, a lone operator drawn as text.
3. Types above "expected" (headings 72 found for 47 expected, 4 tables for 2)
   are DOCX blocks the checker counts that the presentation XML does not;
   they are not losses (not inspected).
4. The 1995-03 checker used for the "before" run is no longer on disk. The
   "after" run used the 1995-04 copy of the same script (metanorma/metanorma
   lane 1995-04); on the documents the two fixes do not touch the missing
   counts are identical to the 1995-03 run.

## Repeat

Gems: `bundle install --gemfile=.scratch/qa-docx/Gemfile` where that Gemfile is
`gemspec path: "../.."` plus the repo Gemfile gems (canon, kaleidl, leptris,
metanorma-plugin-lutaml, openssl, rake, sassc-embedded, diff-lcs, rubyzip,
nokogiri). **No gem was swapped in with `path:`**; all resolve from rubygems:
metanorma 3.6.14, isodoc 3.7.50, uniword 1.7.21, lutaml 0.12.39,
lutaml-model 0.8.219, mml 2.4.16. One workaround: loading mml 2.4.16 fails
(`Lutaml::Model::GlobalContext.publish_snapshot!` undefined) because the
lutaml-model 0.8.219 gem shadows the newer `lutaml/model` of the lutaml 0.12.39
gem; `LUTAML_LIB=<lutaml 0.12.39 gem>/lib` puts that copy first.

```
QA_GEMFILE=.scratch/qa-docx/Gemfile LUTAML_LIB=.../lutaml-0.12.39-arm64-darwin/lib \
  CHECK_SCRIPT=.../docx_content_check.rb ruby scripts/docx-qa/run.rb scripts/docx-qa/LIST.tsv OUT_AFTER
# before: put the four files of 7a1861ade340 in BASE/lib/metanorma/iso/docx/..., rename their module IsoDoc to Metanorma, and add BASE/lib as third argument
ruby scripts/docx-qa/table.rb OUT_BEFORE OUT_AFTER
# rows (paragraphs split by element) and the id list with the DOCX style found:
CHECK_SCRIPT=.../docx_content_check.rb ruby scripts/docx-qa/rows.rb scripts/docx-qa/LIST.tsv OUT_BEFORE OUT_AFTER scripts/docx-qa/rows.tsv
ruby scripts/docx-qa/classify.rb scripts/docx-qa/LIST.tsv OUT_AFTER scripts/docx-qa/missing.tsv
```

`rows.tsv` and `missing.tsv` are committed: they are the ids by element kind
(no document text). `spec/scripts/docx_qa_classify_spec.rb` covers the split.

If the original LIST is found, run the same script on it.
