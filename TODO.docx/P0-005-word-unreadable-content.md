# 088: DOCX "won't open" — root cause investigation

## Symptom
User reports `rice-dis-output-latest.docx` won't open in Word.

## Validation performed
- ZIP structure: Valid, 27 entries
- document.xml: Valid XML, no parse errors
- Content_Types: All overrides match existing files
- Styles: All 39 pStyles + 12 rStyles are defined in styles.xml
- Numbering: All numId references are defined
- Footnotes: All footnote IDs 1-8 are defined and have content
- Hyperlinks: 69 with anchor (valid), 6 with r:id (all in rels)
- Section properties: 3 sectPr, matching reference pattern
- Relationship IDs: All rIds in document.xml.rels point to existing files

## Potential causes
1. **Custom XML parts** — `docProps/custom.xml` exists in output but not in reference. Word may reject custom properties with unexpected attributes.
2. **Template-derived infrastructure** — Settings, styles, etc. are copied from the DIS template. If the template has features incompatible with the user's Word version, this could cause issues.
3. **Image CID references** — The output has inline images that may reference temporary files.
4. **Encoding issues** — Check if any text contains characters that Word can't handle.

## Immediate fix to try
1. Remove `docProps/custom.xml` and its content type override
2. Test opening after each removal to isolate the cause

## Status: DONE (verified in Microsoft Word, 2026-11-19; re-verified on 3.5.42, 2026-12-02)

## Verification (2026-11-19)
- rice.presentation.xml rendered to DOCX at ac2393fb (lane/1728-cards-batch4), opened in Microsoft Word read-only: no "unreadable content" or repair dialog.
- Table of contents entries clicked in Word jump to their headings.

## Re-verification on the 3.5.42 baseline (2026-12-02)

The 2026-11-19 verification predated the Dec 1 wave (#1945–#1948, #1953).
Re-rendered `spec/fixtures/iso/is/document-en.dis.presentation.xml` through
the documented one-process render (metanorma-iso v3.5.42 worktree, deps in
`versions.txt`) and re-ran the gate:

- Opened in Microsoft Word for Mac: no "unreadable content" or repair
  dialog; the document opens, OMML math renders, and the file mtime is
  unchanged after close (no repair + save). Baseline artifacts at
  `~/metanorma/baselines/138-14/` (`dis.doc`, `dis.docx`, `versions.txt`).
- 26-point OOXML audit green (ZIP attributes, XML well-formedness, control
  bytes, content types, rel targets, style/numId/footnote/hyperlink
  resolution, required styles, sectPr position, pPr/rPr ordering, no
  LF/CR/TAB in `w:t`, mc:Ignorable declarations, custom.xml, image media).
- Not a defect: Word's "This document contains fields that may refer to
  other files … update the fields?" yes/no prompt on open. It is the
  deliberate `w:updateFields` set by the ToC builder so Word refreshes
  cached ToC page numbers; answering Yes refreshes, No keeps them. It is
  not the corrupt-file dialog. (Superseded in 3.5.44: `w:updateFields` is
  dropped outright — c2f4e88e — Word auto-evaluates the ToC's PAGEREF
  fields during on-open pagination either way, so the prompt is gone.)

### Strict OOXML (transitional schema) findings — none Word-blocking

Validation against the transitional schema set (uniword `data/schemas`,
`xmllint`) leaves only tolerated artifacts:

1. `word/settings.xml`: `w:docVars` serialized after `w:rsids` — the
   reconciler anchored `w:rsids` on `w:compat` unconditionally. Fixed
   upstream in metanorma/uniword#127 (anchor on docVars when present).
2. `word/styles.xml`: `Heading6` (outlineLvl before spacing, predates the
   repo) and `zzCopyrightaddress` (jc inserted after contextualSpacing by
   96c49337) violated the CT_PPrBase sequence. Fixed in
   `data/iso-dis/template.docx` on this lane.
3. `word/document.xml`: OMML `m:dPr` children serialize as
   `begChr, endChr, sepChr, grow` (sepChr must precede endChr). Plurimath
   `to_omml` emits that order and lutaml-model's ordered mapping preserves
   it through `Omml.parse`. Word renders the construct correctly (verified
   in the same open). Write-up for the owner; plurimath/omml are outside
   the auto-file org list.
4. The remaining `mc:Ignorable`-attribute and `w14:`/`w15:`/`w16cid:`
   extension-attribute "errors" are xmllint MCE limitations; Word's own
   files carry the same constructs.

