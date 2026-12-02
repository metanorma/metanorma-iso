# TODO 005: Verify DOCX opens in Word without "unreadable content" error

## Status: DONE (verified in Microsoft Word, 2026-11-19; re-verified on 3.5.42, 2026-12-02)

## Context
All known XML-level fixes have been applied:
- xml:space="preserve" for newline/whitespace content (TODO 001)
- Hyperlink text uses Text.cast (TODO 002)
- ZIP internal_file_attributes=0 (already in place)
- Numeric rId format in relationships (already in place)
- FrozenError fixes for element_order (TODO 004)

## Structural analysis confirms:
- XML is well-formed, no parse errors
- All namespace prefixes declared on root
- Element ordering correct (pPr before r, tblPr before tblGrid, etc.)
- body ends with sectPr
- 104 matched bookmarks (no duplicates)
- 22 matched footnote references
- Tables have valid gridAfter
- No control characters, BOM, or encoding issues
- All cross-part relationship references valid
- Content types correct for all parts

## Test file
Generated: `data/rice_fixed9.docx`

## Steps
1. Open `data/rice_fixed9.docx` in Microsoft Word
2. Verify no "unreadable content" dialog appears
3. If dialog still appears, extract and compare with Word's repaired version

## Verification (2026-11-19)
- rice.presentation.xml rendered to DOCX at ac2393fb (lane/1728-cards-batch4), opened in Microsoft Word read-only: no "unreadable content" or repair dialog.
- Table of contents entries clicked in Word jump to their headings.

## Re-verification on the 3.5.42 baseline (2026-12-02)

- DIS-fixture DOCX (one-process render, metanorma-iso v3.5.42 worktree,
  see P0-005 for the full gate) opened in Microsoft Word for Mac: no
  "unreadable content" or repair dialog; document opens, OMML math
  renders, file mtime unchanged after close without saving.
- The only prompt on open is Word's "This document contains fields that
  may refer to other files. Do you want to update the fields in this
  document?" — driven by the deliberate `w:updateFields` from the ToC
  builder so Word refreshes cached ToC page numbers. Not a corruption
  warning; answering either way opens the document. (Superseded in
  3.5.44: `w:updateFields` is dropped outright — c2f4e88e — because Word
  auto-evaluates the ToC's PAGEREF fields during on-open pagination with
  or without the flag, so the prompt no longer appears at all.)
- Test-placement caveat for future manual runs: do not open test
  artifacts from `/tmp` — after answering Yes, macOS asks Word to grant
  access to /tmp, which Word cannot. Use a user folder (the baselines
  now live at `~/metanorma/baselines/138-14/`).
- Figure rendering defect observed on the same artifact is tracked and
  fixed in P1-014.
