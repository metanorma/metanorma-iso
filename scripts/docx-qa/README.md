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
- After: this branch, main `3d577309` (includes #2112-#2117).
- Content check: `script/docx_content_check.rb` from metanorma/metanorma lane
  1995-03 (the one DOCX-RESULTS is said to come from is not on file).
- Adapter: `IsoDoc::Iso::Docx::Adapter.new(template: :dis)`, as `docx.rb`.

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

## Result: before == after on every document

Missing = ids the checker names (or the shortfall when larger), per type,
`before -> after / expected`, all 18 documents:

One row per element kind, `before -> after / expected`. The checker has one
`paragraphs` type; `rows.rb` splits it by the element each missing id names
in the presentation XML (`rows.tsv`; the ids and the kind of each are in
`missing.tsv`, so they are in git). Expected comes from the checker's own
blocks, so the paragraph rows add up to its 3615.

| row | missing before -> after | expected |
|---|---|---|
| headings | 237 -> 237 | 812 |
| paragraphs (plain `<p>`, incl. formula-key `dd`) | 84 -> 84 | 2316 |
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
| math (ids named: 9 in examples, 8 in paragraphs, 2 in tables) | 29 -> 29 | 376 |

Captions are not a type of the checker: a figure's caption is the key that
matches the figure, so a lost caption shows as a figure row, not as its own
row. There is no caption row to report.

Per document, after (before is identical on every document), by row, all rows
with a loss. Doc index = the `LIST.tsv` first column:

```
is-en, is-dis, is-wd, iso-is-en, iso-is-dis, rice-example
                     headings:20/47  paragraphs:6 (5 formula-key `dd`, 1 figure footnote)  notes:1 (figure note)  math:1
amd-damd, amd-final, amd-wd
                     headings:1/12  paragraphs:10  quotes:10  notes:1  figures:2  images:2  (of 4)
amd-fdamd            headings:1/13  paragraphs:12  quotes:13  notes:1  figures:2  images:2  (of 4)
guide                headings:4/16  paragraphs:6  definition-list terms:6
technical-specification, technical-report, iwa, pas   headings:4/14
directives-part2     headings:60/244  list items:8  examples:10  notes:1  math:23 shortfall (13 ids: examples 9, paragraphs 2, tables 2)
directives-part1     headings:33/163  notes:1
docx-parity          none
```

Each run writes `<doc>.json` with the ids (kept out of git; run again).

## What the numbers say

1. **The fixes are not exercised by this set, so it neither proves nor
   disproves them.** Hand check of the gaps the fixes target, in the
   presentation XML of the set: no figure key `dl` in a figure, no preface
   `abstract`, no references section with a table, no sourcecode caption and no
   sourcecode footnote (searched with grep; the figure-key search was a regexp
   over the files and found none). The only `sourcecode` is one block in the
   rice documents; its caption/footnote were not looked at. Preface order was
   not checked by hand beyond the guide (Contents, Foreword, Introduction in
   source order). Those fixes are covered by their own specs
   (#2113-#2117), not by this run.
2. Cause of every remaining loss, row by row. Method: `classify.rb` looks each
   missing id up in the presentation XML, then looks for that element's text
   in the DOCX (exact paragraph, else part of a longer paragraph, else
   none; a heading without its number), and prints the DOCX style found
   (`missing.tsv`, last column). Only one loss is a text that the DOCX lacks;
   the rest are in the DOCX and are counted as missing by the checker.

   | row (missing) | docs | text in the DOCX? | cause |
   |---|---|---|---|
   | headings (237) | all 17 but docx-parity: is-en, is-dis, is-wd, iso-is-en, iso-is-dis, rice-example 20 each; directives-part2 60; directives-part1 33; guide, technical-specification, technical-report, iwa, pas 4 each; amd-* 1 each | yes, all 237 | 196: Word numbers headings from the style (`numPr` in Heading1-4, a2-a4, ANNEX of the template; checked in styles.xml), so the DOCX text is "Determination" where the presentation has "6.5.1 Determination"; the checker pairs a changed text only at 50 % word overlap, which a deep number (6.5.1, A.1) breaks (read from the checker, not run). 27: the "Contents" and "COPYRIGHT PROTECTED DOCUMENT" titles are in the DOCX with the zzContents / zzCopyright styles, not a heading style. 2 "Notice" (is-wd, amd-wd) and 12 "Tablebody" (directives): same text found under a non-heading style, not looked at further (a table cell of the same text may be a chance match) |
   | paragraphs (84) | amd-* 42, is-*/rice-example 5 each (30), guide 5 (+1 Terms), is-*/rice-example 1 each (6) | 78 yes, **6 no** | amd-*: the amendment content sits twice in the presentation XML (`amend/newcontent`, not skipped by the checker, and its rendered copy); the DOCX has it once (text counted twice in damd: 2 in the XML, 1 in the DOCX). Formula-key and guide definition `dd` (35): found exactly, style Tablebody (the key is a table); why the checker does not pair them is not traced. **6 no = a real loss**: the figure C.1 footnote "The time t90 was estimated to be 18,2 min for this example." (the footnote of a figure key, with math) is in no DOCX paragraph and not in footnotes.xml, in is-en, is-dis, is-wd, iso-is-en, iso-is-dis, rice-example. The adapter cause is not traced yet (the key's other entries are in the DOCX; this footnote body, in the key's `dd`, is not): it needs its own fix and spec in the adapter |
   | amendment quotes (43) | amd-damd 10, amd-final 10, amd-wd 10, amd-fdamd 13 | 39 yes, 4 no | same double count of `amend`; 1 per doc not found by text, not traced |
   | list items (8) | directives-part2 | part of a longer paragraph (ListContinue1) | the DOCX paragraph holds more text than the item (list label); identity not checked |
   | notes (12) | amd-* 1 each (4, Note, found); is-*/rice-example 1 each (6, Figurenote) and directives-part2 1 | found with the "NOTE" label in the same paragraph | text differs by the label; directives-part1 1: "NOTE 2" paragraph found by hand search (style Note), its text differs from the presentation |
   | examples (10) | directives-part2 | 3 found, 7 empty text (math only) | the "EXAMPLE n" label is in the same DOCX paragraph; the math of those paragraphs is in the DOCX as oMath (checked for EXAMPLE 3-8) |
   | definition-list terms (6) | guide | yes (Tablebody 5, TermsAdmitted 1) | not a loss; pairing not traced |
   | figures (8) and images (8) | amd-damd, amd-final, amd-wd, amd-fdamd 2 each | yes (caption "Figuretitle", key "KeyText") | the two figures are in the presentation XML twice (`amend/newcontent` and the rendered copy; damd lines 229-270), the DOCX has them once: expected 4, found 2 |
   | math (29) | is-*/rice-example 1 each (6); directives-part2 23 | 6: lost with the footnote above; directives-part2: not located | the 6 are the t90 of that footnote. directives-part2: 179 expected, 156 oMath in the DOCX; the checker names 13 ids (9 examples, 2 paragraphs, 2 tables), the 23 are **not traced** (10 have no id) |

   Summary: of 237 + 163 + 8 + 8 + 29 = 445 counted losses, the one genuine
   content loss found is the figure footnote of figure C.1 (6 paragraphs +
   6 math, six documents of one fixture family). directives-part2's 23 math is
   unresolved. The rest are checker counting (number in a list-numbered
   heading, a label in the same paragraph, `amend` content counted twice).
   The documents that carry the genuine loss: is-en, is-dis, is-wd,
   iso-is-en, iso-is-dis, rice-example.
3. Types above "expected" (headings 72 found for 47 expected, 4 tables for 2)
   are DOCX blocks the checker counts that the presentation XML does not;
   they are not losses (not inspected).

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
# before: put the four files of 7a1861ade340 in BASE/lib/isodoc/iso/docx/... and add BASE/lib as third argument
ruby scripts/docx-qa/table.rb OUT_BEFORE OUT_AFTER
# rows (paragraphs split by element) and the id list with the DOCX style found:
CHECK_SCRIPT=.../docx_content_check.rb ruby scripts/docx-qa/rows.rb scripts/docx-qa/LIST.tsv OUT_BEFORE OUT_AFTER scripts/docx-qa/rows.tsv
ruby scripts/docx-qa/classify.rb scripts/docx-qa/LIST.tsv OUT_AFTER scripts/docx-qa/missing.tsv
```

`rows.tsv` and `missing.tsv` are committed: they are the ids by element kind
(no document text). `spec/scripts/docx_qa_classify_spec.rb` covers the split.

If the original LIST is found, run the same script on it.
