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
* The running header uses the ISO reference, including its language suffix,
  then the draft and revision date when present. Where there is no ISO
  reference the adapter falls back to the language-tagged identifier.
  The footer uses the publisher abbreviations in ISO-first order.
* The legacy header files and the Simple, DIS and proof Word title pages
  (`word_iso_titlepage.html`, `word_iso_titlepage-dis.html` and
  `word_iso_titlepage-prf.html`) contain no logo or image reference.
  The 11 legacy covers and header/footer parts also had no logo. The new
  covers in `document.xml` and the referenced header/footer parts contain
  no logo. The CSS class `coverpage-logo` alone added no image.
* Both header files define f4 (Simple 245, DIS 273). The legacy converter
  emits a `div.colophon` for published documents. The stylesheet assigns
  it to WordSection4 even though the HTML has no literal WordSection4 div.
  Both published samples use `footer7.xml` on odd and even colophon pages.
  It contains the ICS codes, optional descriptors, the localized price
  line with a live NUMPAGES field, then copyright. The final section
  inherits the body headers.

## Sample comparison

Each row is under `spec/fixtures/samples/` with the `.presentation.xml`
suffix omitted. The comparison follows the section relationships and checks
the visible running text, page fields, cover date, secretariat and translated
amendment line against the legacy file. It normalizes whitespace and ignores
cached field results. These checks cover the listed lines only.

| Sample | Running reference and draft | Change from d02d80c5 to match legacy |
|---|---|---|
| amendment/document-en.damd | ISO 17301-1:2023/DAM 1:2023(E) | Restored French amendment line |
| amendment/document-en.final | ISO 17301-1:2023/Amd 1:2023(E) | Restored French amendment line, ICS 67.060, price and copyright on final page |
| amendment/document-en.wd | ISO 17301-1:2023/AWI Amd 1:2023(E) | Already matched, no translated amendment or colophon |
| guide/document | ISO/FDGuide 99999.2:2020(E) (draft 2020-07-10) | Restored (E) |
| international-standard/document-en.dis | ISO/DIS 17301-1:2023(E) (draft 2023-02-01) | Restored (E) |
| international-standard/document-en | ISO 17301-1:2023(E) (draft 2023-02-01) | Restored (E), ICS 67.060, price and copyright on final page |
| international-standard/document-en.wd | ISO/AWI 17301-1:2023(E) (draft 2023-02-01) | Restored (E) and Secretariat: SAC on the compact cover |
| international-workshop-agreement/document | ISO/FDIS IWA 30-1.2:2019(E) (draft 2019-10-15) | Restored (E) |
| publicly-available-specification/document | ISO/FDPAS 23263:2019(E) | Restored (E) and Date: 2019-09 from the publication date when the updated date is empty |
| technical-report/document | ISO/FDTR 29166:2011(E) (draft 2011-12) | Restored (E) |
| technical-specification/document | ISO/FDTS 17755-2-2:2020(E) (draft 2020-08-06) | Restored (E) |

The three international-standard samples each have one callout after
`each do |x|`. Legacy Word shows `<1>`. DOCX shows a superscript `(1)` at the
same position, as required by `sourcecode_renderer_spec.rb` and
`adapter_spec.rb`. The other eight samples contain no sourcecode callouts.

Two additional comparisons used the 2016 rice fixtures under `spec/fixtures/iso/`.

* `amd/document-en.final.presentation.xml` kept the French amendment line
  and the reference `ISO 17301-1:2016/Amd 1:2017(E)`. Its final footer
  matched ICS 67.060, the NUMPAGES price line and the 2017 copyright.
* For a joint-publisher check, a copy of `is/document-en.dis.presentation.xml`
  with 48 cross-references had IEC inserted before ISO as a publisher.
  Both converters produced `ISO/DIS 17301-1:2016(E)` and
  `© ISO/IEC 2016 – All rights reserved`. The input has a revision date
  without a draft identifier, so neither header has a draft suffix.
