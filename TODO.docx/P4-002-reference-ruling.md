# P4-002 — Reference ruling for cover, header/footer and copyright

Recorded 2026-12-01 against checkout `abb1547835eb4f9e58bef1a03c93e2d5a84f505d`.
Status: reference investigation complete; unresolved acceptance choices are
escalated below, except point 4 (#1840), which the owner settled on 2026-12-02.
This document authorizes no renderer or template change.

## Evidence and limits

The numbering follows [P4-001](P4-001-peter-review-matrix.md), rows 1, 2 and 4,
which records the DIS fixture comparison at `c2773721`. Those are markup
observations, not a Word pagination or visual acceptance test. This investigation
reads the template XML and history; it does not regenerate that baseline.
Peter's two project columns remain **needs Peter's exact input** under the
2026-12-01 PM decision. Their source revisions, assets and reviewed DOC/DOCX
files remain requested in P4-001, “Missing comparison inputs”.

[Issue #1728](https://github.com/metanorma/metanorma-iso/issues/1728) requires
Simple for pre-DIS stages and DIS for DIS and later, with acceptance measured
against previously submitted MHTML artifacts of the matching stage.
[Peter's report](https://github.com/metanorma/metanorma-iso/issues/1728#issuecomment-7086984266)
describes two IS documents. A Simple-stage example cannot settle their layout.
The tracked DIS fixture is also not an accepted submission merely because we
can build it.

The following files were inspected directly with Rubyzip and Nokogiri. Part
paths below are inside these archives; paragraph indices are one-based XPath
`/w:document/w:body/w:p[N]`, not visual page numbers.

| Reference | Tracked file | SHA-256 at the inspected checkout |
|---|---|---|
| S | [Simple template](../data/iso-simple/template.dotx) | `5e1253029e5b3c91dd174a92c494204050ace552b4bb236d4739faa68b9c3a50` |
| D | [DIS template](../data/iso-dis/template.docx) | `ea92da771b05d1b5b4cdc26615543912d44c09b6fd8943b2f2b223ad53c32a04` |

These are repository-maintained templates, not untouched ISO originals.
In particular, [96c49337](https://github.com/metanorma/metanorma-iso/commit/96c4933741e300a12f90c3cb1423feeb57ba584f)
changed both templates' copyright styles and the DIS header/footer renderer to
match DOC. It added left alignment, added DIS blue text and removed copyright
style borders. Thus current DOC/DOCX agreement is not independent acceptance
evidence. The predecessor archives, inspected with
`git show 96c49337^:data/iso-simple/template.dotx` and
`git show 96c49337^:data/iso-dis/template.docx`, have SHA-256
`e64ed8360c464a9b26f33fa61cca2ad82c0fefceebcc82f11d7e94814f980766` and
`9d1621b1adc792c8937719e12a14279a9f0702b50fddd198f7f3b01fef5f28ea`
respectively. They establish earlier repository behavior, not certified ISO
provenance either. The DIS [style-library metadata](../data/iso-dis/styles.yml)
names `20250530-ISO_DIS_15926-100.docx` with a different reference hash,
`3d500eabc9564a8872edce573a2c1daee39de5e70282d4e061b5d9a53e64954c`;
that named original is not tracked here.

No accepted submitted artifact of a verified matching stage was available for
this comparison. [P1-004](P1-004-copyright-on-cover-page.md) records prior
measurement of the private ISO 5878 submission dated 20260429 and ISO 2533
submission dated 20260907, but only establishes page ordering for this topic.
It supplies neither their local paths nor measurements of title formatting,
header alignment or copyright colour/borders. It cannot decide those properties.
Private input and output files must stay out of this repository.

## Disposition

| Point | Reproduction recorded in P4-001 | Ruling and downstream gate |
|---|---|---|
| 1 — Cover | DOC/DOCX title structure differs on the DIS fixture; PDF was not built. | **Cited ruling for PDF:** matching PDF cover styling is not required. **Escalated for DOC/DOCX:** split DIS title versus the accepted DOC title treatment needs a matching-stage submitted artifact. Keep any fix for this remaining cover difference blocked. |
| 2 — Header/footer alignment | **Did not reproduce** in the inspected DIS fixture markup: both outputs have alternating left/right headers and left-aligned copyright footer paragraphs. | **Decided 2026-12-01:** Keep the current DOC-matching layout from 96c49337. See the Point 2 ruling below for the reopening criterion. |
| 4 — Copyright after cover | **Did not reproduce** for the reported boxed DOCX on 3.5.31–3.5.41; the box and colour were fixed in 3.5.31 and the justification in 3.5.42. | **Decided 2026-12-02 by the owner** ([#1840 comment](https://github.com/metanorma/metanorma-iso/issues/1840#issuecomment-7338763124)): no box, blue `0000FF`, body justified, address lines left. Guarded by `spec/isodoc/docx/copyright_colour_spec.rb`. See section 4 for the reopen criterion. |

These gates concern future fixes; they do not request reopening or reverting
already-landed work. “Did not reproduce” applies only to the named fixture and
properties inspected, not to Peter's unavailable documents.

## 1 — Cover: stage-specific evidence

The [owner's follow-up](https://github.com/metanorma/metanorma-iso/issues/1728#issuecomment-7098463988)
explicitly treats the DOCX/PDF cover difference as intentional. Do not use the
PDF cover as a target for either Word template.

| Property | Simple evidence (S) | DIS evidence (D) |
|---|---|---|
| Title style and structure | `word/document.xml` p[4]: one title paragraph, no explicit `w:pStyle`, direct 16 pt text with a bold “Title” label. `zzCover` and `CoverTitleA1` are absent from `word/styles.xml`. | `word/document.xml` p[5] and p[6]: separate `CoverTitleA1` and `CoverTitleA2`. `word/styles.xml` gives A1 bold 16 pt; A2 inherits A1. |
| Alignment | Direct `w:jc="right"` on identifier, committee and date (p[1..3]); direct left on title (p[4]); centre on stage badge (p[6]). | `zzCoverlarge` inherits right alignment from `zzCover` for metadata. Title styles inherit `BaseHeading`, with no explicit `w:jc` in that chain or paragraph: default left alignment, not the right-aligned metadata style. |
| Colour | Cover-title formatting sets no explicit colour; it does not prescribe blue. | No explicit colour in the title paragraphs or A1/A2/BaseHeading chain; it does not prescribe blue. |
| Box treatment | Title has no paragraph border. Stage badge and warning paragraphs (p[6], p[8..10]) have direct single borders. `zzwarninghdr`/`zzwarning` also define borders in `word/styles.xml`. | Title paragraphs and their style chain have no paragraph border. Simple's warning styles are absent; the DIS mapping uses `Notice`. |

P4-001 instead records the fixture DOC's combined bold `zzCover` title and
part, versus DOCX's A1/A2 split. The template supports the latter structure,
but no accepted matching-stage submission was compared. The older CD cover
measurements in [P2-007](P2-007-cover-page-structure.md) concern a different
stage and do not settle this DIS/IS choice.

**Escalation to Ronald:** retain the split title and template formatting above,
or adopt the combined-title treatment from a verified accepted DIS/IS MHTML
submission? Supply that artifact, its matching presentation XML/source revision
and stage, or explicitly rule on the conflict. PDF imitation is already ruled
out. Do not change cover styles based only on the fixture difference.

## 2 — Headers and footers: conflicting alignment references

In D, `word/header1.xml` through `header4.xml` use `HeaderCentered`; the style
in `word/styles.xml` explicitly centres the paragraph. `word/footer1.xml`
through `footer4.xml` contain two centred paragraphs: `FooterCentered` for
copyright, then `FooterPageRomanNumber` or `FooterPageNumber` for the PAGE
field. These styles/paragraphs prescribe no explicit text colour or paragraph
box. The page number is on a separate line, not at the outer edge of one line.

S has different layouts within the same template. `word/header1.xml` uses
`Header` with direct left alignment; `header2.xml` and `header3.xml` use
`Header` with direct centre alignment. Footers 1, 3 and 5 use `Footer` with
PAGE before copyright and a tab; footers 4 and 6 have two directly centred
paragraphs; footer 2 has one directly centred copyright paragraph styled
`Header`. These paragraphs/styles have no paragraph box or explicit text
colour. Section references in `word/document.xml`, resolved through
`word/_rels/document.xml.rels`, determine which part applies; file numbers
alone do not mean odd or even pages. Do not apply one global alignment to S.

Decided 2026-12-01 under the 2026-11-18 style rule: keep the current DOC-matching layout from 96c49337. Reopen only if an accepted DIS/IS submission of the same stage shows a different layout that the template defines, for a named section and odd or even page.

## 4 — Copyright: style versus direct formatting

| Evidence | Style, alignment, colour and box treatment |
|---|---|
| D now | `word/document.xml` p[8..16] uses `zzCopyright` / `zzCopyrightaddress`. In `word/styles.xml`, `zzCopyright` specifies `w:jc="both"` (justified) and `0000FF` blue; `zzCopyrightaddress` pins `w:jc="left"`. Neither style nor those paragraphs has a border (no `pBdr`). |
| D before 96c49337 | `word/styles.xml`, `w:style[@w:styleId='zzCopyright']`: single auto-colour borders on all four sides, no explicit text colour, and no alignment override; `Normal` supplies `w:jc="both"` (justified). This is materially different from D now. |
| S now | `zzCopyright` in `word/styles.xml` is blue `0000FF`, `w:jc="both"` and unboxed; the Simple template has no separate address style, so the address lines are justified too. However, `word/document.xml` p[16..24] adds direct borders and run colour `auto`. The specimen copyright is therefore boxed with automatic text colour, despite the patched style. The first paragraph directly sets left alignment. The owner ruling below covers the verified DIS/IS stage only; this Simple specimen difference is unresolved. |
| S before 96c49337 | `zzCopyright` has blue single borders and blue text, inherits justified `Normal`, and has no left override. The document's direct run colours and borders must still be considered; reading the style alone does not describe the specimen. |

Both current templates place copyright after the cover section break (D p[7],
S p[15]); P1-004 independently records the existing ordering fix. Page
placement does not decide colour, justification or box treatment.

**Decided 2026-12-02 by the owner (Ronald)**, in
[#1840](https://github.com/metanorma/metanorma-iso/issues/1840#issuecomment-7338763124),
verified against the DOC baseline on the IS (stage 60) fixture: the page-2 ISO
copyright block has no box, blue `0000FF` text, a justified body (matching DOC
`p.zzCopyright { text-align: justify }`) and left-aligned address lines.

- Box removed and text set to `0000FF` in 3.5.31
  ([96c49337](https://github.com/metanorma/metanorma-iso/commit/96c4933741e300a12f90c3cb1423feeb57ba584f)).
- Body justified and `zzCopyrightaddress` pinned left in
  [PR #1953](https://github.com/metanorma/metanorma-iso/pull/1953)
  ([eb18465e](https://github.com/metanorma/metanorma-iso/commit/eb18465e)), shipping in 3.5.42.
- Guard: [`copyright_colour_spec.rb`](../spec/isodoc/docx/copyright_colour_spec.rb)
  asserts the style colour, no `pBdr`, `jc=both`, and the left address style.

Plan departure: table rebuilt from template history, not the owner comment.

Comparison (DIS template, IS fixture). Sources: **[A]** commit message of
eb18465e; **[B]** `git diff eb18465e^ eb18465e -- data/iso-dis/styles.yml`
(zzCopyright `alignment: left` → `both`; `alignment: left` added to
`zzCopyrightaddress`); **[C]** the “D before 96c49337” row above
(`git show 96c49337^:data/iso-dis/template.docx`, `word/styles.xml`); **[D]**
`copyright_colour_spec.rb`.

| | DOC baseline | DOCX 3.5.30 | DOCX 3.5.31–3.5.41 | DOCX 3.5.42 |
|---|---|---|---|---|
| Box | none [A] | boxed, single borders [C] | none [A] | none [D] |
| Colour | blue [A] | auto, no explicit colour [C] | `0000FF` [A] | `0000FF` [D] |
| Body alignment | justified [A] | justified, inherited from `Normal` [C] | left [A][B] | justified [B][D] |
| Address lines | left [A] | not recorded | not recorded | left [B][D] |

**Reopen criterion:** reopen only if an accepted submission of the verified
DIS/IS stage shows a different copyright treatment; use that document as the
reference. Do not infer a change from the fixture alone.

## Verification

Inspected the two archive hashes, cover/copyright paragraphs, relevant styles
and inheritance, header/footer parts, and the pre-96c49337 copyright styles.
The cited current and historical values are XML observations; automatic
colour is not a measured screen colour. No Word visual or private-artifact
parity comparison was possible. No rendering behavior or executable spec is
changed by this documentation-only card.

The prescribed Ruby 3.4.8 `check.rb` completed successfully: specs skipped
(no library/spec changes), RuboCop skipped (no Ruby changes). All six local
Markdown reference links resolve, and the new file has no whitespace errors.
