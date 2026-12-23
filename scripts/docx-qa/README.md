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

| type | missing before -> after | expected |
|---|---|---|
| headings | 237 -> 237 | 812 |
| paragraphs (also list items, captions, notes, dl terms, bibitems, code, term sources) | 163 -> 163 | 3615 |
| tables / table rows / table cells | 0 / 0 / 0 -> 0 / 0 / 0 | 48 / 458 / 1538 |
| figures = images | 8 -> 8 | 72 |
| footnotes | 0 -> 0 | 30 |
| formulas | 0 -> 0 | 26 |
| math | 29 -> 29 | 376 |

Per document (type:before->after/expected; types not listed have 0 missing):

```
is-en, is-dis, is-wd, rice-example   headings:20->20/47 paragraphs:7->7/194 math:1->1/31
iso-is-en, iso-is-dis                headings:20->20/47 paragraphs:7->7/192 math:1->1/36
amd-damd, amd-final, amd-wd          headings:1->1/12 paragraphs:21->21/55 figures:2->2/4 images:2->2/4
amd-fdamd                            headings:1->1/13 paragraphs:26->26/64 figures:2->2/4 images:2->2/4
guide                                headings:4->4/16 paragraphs:12->12/56
technical-specification, -report, iwa, pas   headings:4->4/14
directives-part2                     headings:60->60/244 paragraphs:19->19/1027 math:23->23/179
directives-part1                     headings:33->33/163 paragraphs:1->1/897
docx-parity                          none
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
2. Remaining losses, not in the target of #2112-#2117. I looked at the guide
   only: 2 of its 4 missing headings are the boilerplate copyright clause title
   and the "Contents" title, and 2 of its 12 missing paragraphs are
   boilerplate paragraphs (DOCX-RESULTS did not assess cover and ToC). I did not
   look at the other ids: the causes of the rest (all other headings and
   paragraphs, the amendments' 21-26 paragraphs and 2 of 4 figures, the
   directives' 23 math) are **not traced**. The ids are in each run's
   `<doc>.json`.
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
```

If the original LIST is found, run the same script on it.
