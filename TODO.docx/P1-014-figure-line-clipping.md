# 088b: Figures clipped to a sliver by the Normal exact line rule

## Status: DONE (fixed on lane/1728-p0-wordopen, 2026-12-02)

## Symptom

User reports DOCX figures "not properly showing, only showing some half or
not showing" — inline figure images render as a thin sliver (the bottom
edge only) above the caption; some figures appear almost entirely missing.

## Root cause

The DIS template's `Normal` style carries
`<w:spacing w:after="160" w:line="249" w:lineRule="exact"/>`. The
`FigureGraphic` style (based on `BaseText`, which does not override the
line rule) inherits that EXACT 249-twip line height, and Word (and
LibreOffice) clip inline drawings to the fixed line height. A figure
2.5in tall in a 249-twip line shows only the bottom ~0.17in.

Evidence:
- All five drawings in the DIS-fixture output are `wp:inline` in
  `FigureGraphic` paragraphs with no direct spacing override.
- The emitted extents match the source pixel aspect ratios exactly, so
  sizing was never the problem — clipping was.
- The DOC baseline renders the same figures full-height: its figure
  paragraphs carry `class="figure"` with no line-height constraint.
- A/B LibreOffice render of the fixture output before/after the fix:
  pre-fix Figure A.1 is a sliver and Figure C.2 subfigures are bottom
  arcs; post-fix both render complete (page count moves 20 → 21).
- User observed the clipping on the same artifact opened in Microsoft
  Word; Word truncated identically.

## Fix

- `data/iso-dis/template.docx` `FigureGraphic` spacing gains
  `w:line="240" w:lineRule="auto"` (single spacing, line grows to the
  image height). `Normal`'s exact 249 rule is untouched so body-text
  layout parity with the DOC baseline is preserved.
- `data/iso-dis/styles.yml` mirrors the FigureGraphic spacing.

## Verification (2026-12-02)

- Re-rendered DIS fixture: emitted `word/styles.xml` carries
  `<w:spacing w:before="240" w:after="120" w:line="240" w:lineRule="auto"/>`
  on `FigureGraphic`.
- LibreOffice A/B: figures render complete in the post-fix output.
- Style specs green (style_mapping, style_resolver, integrity,
  template_provenance — 144 examples).
