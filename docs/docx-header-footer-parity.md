# ISO Word headers and footers

The comparison uses the 11 presentation XML files under `spec/fixtures/samples`.
The legacy files were rendered with the ISO Word converter from `fd7263388594`.
The new files were rendered through the ISO processor's `:doc` route. Both
`:doc` and `:docx` now produce a DOCX package.

For each section, follow the `w:headerReference` and `w:footerReference` IDs in
`word/document.xml` through `word/_rels/document.xml.rels`. The part names below
are relative to `word/`. The two WD samples use Simple. The other nine use DIS.
The templates select different parts for even and odd pages, enabled by
`w:evenAndOddHeaders` in `word/settings.xml`.

## Simple

The source is `lib/isodoc/iso/html/header.html` at the base commit. The
`@page` rules in `wordstyle.scss` lines 1278–1358 select these lines.

| Legacy ID and line | Page | Content in reading order | DOCX part |
|---|---|---|---|
| eha 66 | Cover, even | Reference and draft information | header1.xml |
| efa 73 | Cover, even | PAGE, copyright | footer1.xml |
| fa 91 | Cover, odd | Copyright only | footer2.xml |
| eh2 101, eh2l 106 | Front and body, even | Reference and draft information | header2.xml |
| h2 111, h2l 116 | Front and body, odd | Reference and draft information | header3.xml |
| ef2 121, ef2l 137 | Front, even | PAGE, copyright | footer3.xml |
| f2 153, f2l 167 | Front, odd | Copyright, PAGE | footer4.xml |
| ef3 181, ef3l 198 | Body, even | PAGE, copyright | footer5.xml |
| f3 215, f3l 230 | Body, odd | Copyright, PAGE | footer6.xml |

The odd cover has no header. The Simple template reuses the front headers for
the body. The landscape variants (IDs ending in `l`) have the same line
content as the portrait variants. The samples exercise the portrait sections.

## DIS

The source is `lib/isodoc/iso/html/header-dis.html` at the base commit.
The `@page` rules in `wordstyle-dis.scss` lines 1807–1888 select these lines.

| Legacy ID and line | Page | Content in reading order | DOCX part |
|---|---|---|---|
| fh1 118 | Cover | Blank | header5.xml on even pages, no odd header |
| ff1 124 | Cover | Blank | footer5.xml even, footer6.xml odd |
| eh2 131, eh2l 136 | Front and body, even | Reference and draft information | header1.xml front, header3.xml body |
| h2 141, h2l 148 | Front and body, odd | Reference and draft information | header2.xml front, header4.xml body |
| ef2 153, ef2l 169 | Front, even | PAGE, copyright | footer1.xml |
| f2 185, f2l 199 | Front, odd | Copyright, PAGE | footer2.xml |
| ef3 213, ef3l 229 | Body, even | PAGE, copyright | footer3.xml |
| f3 245, f3l 259 | Body, odd | Copyright, PAGE | footer4.xml |

DIS also defines eha (69), eh1 (76) and h1 (81) with the same reference
and draft line, ef1 (89) with PAGE then copyright and f1 (104) with copyright
then PAGE. The DIS cover rules select blank fh1 and ff1 instead. None of
those five unused IDs supplies an additional visible line.

## Fields, identifiers and images

* PAGE is a Word field with begin, instruction, separator and end runs.
  The front section uses `w:pgNumType w:fmt="lowerRoman"`. The body starts
  decimal numbering at 1. The copyright line carries ©, the holder, year,
  a dash and the localized rights notice.
* The eight samples with an `iso-with-lang` identifier use the DOCX template's
  `(en)` language tag where the legacy reference used `(E)`. The three
  amendments supply only `iso-reference` for this purpose and keep `(E)`.
  With that language notation accounted for, the identifier, draft suffix,
  copyright text and PAGE order matched across all 11 pairs.
* The legacy header files and the Simple, DIS and proof Word title pages
  (`word_iso_titlepage.html`, `word_iso_titlepage-dis.html` and
  `word_iso_titlepage-prf.html`) contain no logo or image reference.
  The 11 legacy covers and header/footer parts also had no logo. The new
  covers in `document.xml` and the referenced header/footer parts contain
  no logo. The CSS class `coverpage-logo` alone added no image.
* Both header files define f4 (Simple 245, DIS 273) for WordSection4 and
  WordSection5. Its four lines are optional ICS codes, optional descriptors,
  the price based on NUMPAGES, and copyright. All 11 legacy documents ended
  at WordSection3. No f4 line was displayed and there is no dedicated f4
  part in the three-section DOCX layout.
