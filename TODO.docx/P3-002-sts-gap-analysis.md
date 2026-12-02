# 03 - Phase 1: sts-ruby Model Gap Analysis

## Element Coverage Map

Comparing elements found in reference STS XML vs sts-ruby model classes.

Status: 16 "Verify mapping" rows checked against sts-ruby origin/main (8279d6b): 14 mapped, 2 gaps (`target`, `named-content` in `Paragraph`). CLOSED 2026-12-02: both gaps mapped and shipped in sts 0.6.15 (see Status below).

### Front (iso-meta) — Sts::IsoSts::IsoMeta

| STS Element | sts-ruby Class | Status |
|-------------|---------------|--------|
| `title-wrap` | `TitleWrap` | Present |
| `title-wrap/intro` | `TitleIntro` | Present |
| `title-wrap/main` | `TitleMain` | Present |
| `title-wrap/compl` | `TitleCompl` | Present |
| `title-wrap/full` | `TitleFull` | Present |
| `doc-ident` | `DocumentIdentification` | Present |
| `doc-ident/sdo` | `Sdo` (lib/sts/iso_sts/document_identification.rb:18) | Mapped |
| `doc-ident/proj-id` | `ProjId` (lib/sts/iso_sts/document_identification.rb:19) | Mapped |
| `doc-ident/language` | `Language` (lib/sts/iso_sts/document_identification.rb:20) | Mapped |
| `doc-ident/release-version` | `ReleaseVersion` (lib/sts/iso_sts/document_identification.rb:21) | Mapped |
| `doc-ident/urn` | `Urn` (lib/sts/iso_sts/document_identification.rb:22) | Mapped |
| `std-ident` | `StandardIdentification` | Present |
| `std-ident/originator` | `Originator` (lib/sts/iso_sts/standard_identification.rb:22) | Mapped |
| `std-ident/doc-type` | `DocType` (lib/sts/iso_sts/standard_identification.rb:23) | Mapped |
| `std-ident/doc-number` | `DocNumber` (lib/sts/iso_sts/standard_identification.rb:24) | Mapped |
| `std-ident/part-number` | `PartNumber` (lib/sts/iso_sts/standard_identification.rb:25) | Mapped |
| `std-ident/edition` | `Edition` | Present |
| `std-ident/version` | `Version` (lib/sts/iso_sts/standard_identification.rb:27) | Mapped |
| `content-language` | `NisoSts::ContentLanguage` | Present |
| `std-ref[@type]` | `StdRef` | Present |
| `doc-ref` | `DocRef` | Present |
| `pub-date` | `NisoSts::PubDate` | Present |
| `release-date` | `ReleaseDate` | Present |
| `meta-date[@type]` | `NisoSts::MetaDate` | Present |
| `comm-ref` | `CommRef` | Present |
| `secretariat` | `Secretariat` | Present |
| `ics` | `NisoSts::Ics` | Present |
| `page-count` | `PageCount` | Present |
| `std-xref[@type]` | `StandardCrossReference` | Present |
| `permissions` | `Permissions` | Present |
| `permissions/copyright-statement` | `CopyrightStatement` | Present |
| `permissions/copyright-year` | `CopyrightYear` | Present |
| `permissions/copyright-holder` | `CopyrightHolder` | Present |
| `custom-meta-group` | `NisoSts::CustomMetaGroup` | Present |
| `custom-meta-group/custom-meta` | `CustomMeta` (lib/sts/iso_sts/custom_meta_group.rb:14) | Mapped |
| `custom-meta/meta-name` | `MetaName` (lib/sts/iso_sts/custom_meta.rb:31) | Mapped |
| `custom-meta/meta-value` | `MetaValue` (lib/sts/iso_sts/custom_meta.rb:32) | Mapped |
| `is-proof` | `NisoSts::IsProof` | Present |

### Body — Sts::IsoSts::Body / Sts::IsoSts::Sec

| STS Element | sts-ruby Class | Status |
|-------------|---------------|--------|
| `sec[@sec-type]` | `Sec` | Present |
| `sec/label` | `Label` | Present |
| `sec/title` | `Title` | Present |
| `sec/p` | `Paragraph` | Present |
| `sec/list` | `List` | Present |
| `sec/list-item` | `ListItem` | Present |
| `sec/def-list` | `DefList` | Present |
| `sec/def-item` | `DefItem` | Present |
| `sec/disp-formula` | `DispFormula` | Present |
| `sec/inline-formula` | `InlineFormula` | Present |
| `sec/table-wrap` | `TbxIsoTml::TableWrap` | Present |
| `sec/fig` | `Fig` | Present |
| `sec/non-normative-note` | `NonNormativeNote` | Present |
| `sec/non-normative-example` | `NonNormativeExample` | Present |
| `sec/preformat` | `Preformat` | Present |
| `sec/styled-content` | `StyledContent` | Present |
| `sec/array` | `Array` | Present |
| `sec/ref-list` | `RefList` | Present |
| `sec/graphic` | `Graphic` | Present |
| `sec/std` | `Std` | Present |
| `sec/fn-group` | `FnGroup` | Present |
| `sec/xref` | `TbxIsoTml::Xref` | Present |
| `sec/ext-link` | `NisoSts::ExtLink` | Present |
| `sec/term-sec` | `TermSec` | Present |
| `sec/sec` (nested) | `Sec` (recursive) | Present |
| `disp-quote` | `NisoSts::DispQuote` | Present? |

### Term Sections — Sts::IsoSts::TermSec / Sts::TbxIsoTml

| STS Element | sts-ruby Class | Status |
|-------------|---------------|--------|
| `term-sec` | `TermSec` | Present |
| `term-sec/label` | `Label` | Present |
| `tbx:termEntry` | `TbxIsoTml::TermEntry` | Present |
| `tbx:langSet` | `TbxIsoTml::LangSet` | Present |
| `tbx:definition` | `TbxIsoTml::Definition` | Present |
| `tbx:term` | `TbxIsoTml::Term` | Present |
| `tbx:tig` | `TbxIsoTml::TermInformationGroup` | Present |
| `tbx:partOfSpeech` | `TbxIsoTml::PartOfSpeech` | Present |
| `tbx:termType` | `TbxIsoTml::TermType` | Present |
| `tbx:normativeAuthorization` | `TbxIsoTml::NormativeAuthorization` | Present |
| `tbx:note` | `TbxIsoTml::Note` | Present |
| `tbx:example` | `TbxIsoTml::Example` | Present |
| `tbx:source` | `TbxIsoTml::Source` | Present |
| `tbx:see` | `TbxIsoTml::See` | Present |
| `tbx:entailedTerm` | `TbxIsoTml::EntailedTerm` | Present |
| `tbx:subjectField` | `TbxIsoTml::SubjectField` | Present |
| `tbx:usageNote` | `TermInformationGroup#usage_note`, string (lib/sts/tbx_iso_tml/term_information_group.rb:26) | Mapped |
| `tbx:grammaticalGender` | `TbxIsoTml::GrammaticalGender` | Present |
| `tbx:grammaticalNumber` | `TbxIsoTml::GrammaticalNumber` | Present |
| `tbx:pronunciation` | `TbxIsoTml::Pronunciation` | Present |

### Back — Sts::IsoSts::Back

| STS Element | sts-ruby Class | Status |
|-------------|---------------|--------|
| `app-group` | `AppGroup` | Present |
| `app` | `App` | Present |
| `app/label` | `Label` | Present |
| `app/title` | `Title` | Present |
| `ref-list[@content-type='bibl']` | `RefList` | Present |
| `ref[@id]` | `Ref` | Present |
| `ref/label` | `Label` | Present |
| `ref/mixed-citation` | `MixedCitation` | Present |
| `ref/std` | `Std` | Present |
| `ref/std-ref` | `StdRef` | Present |
| `fn-group` | `FnGroup` | Present |
| `fn` | `Fn` | Present |

### Inline (within Paragraph and other mixed-content elements)

| STS Element | sts-ruby Class | Status |
|-------------|---------------|--------|
| `bold` | `Bold` | Present |
| `italic` | `Italic` | Present |
| `sc` (small caps) | `NisoSts::Sc` | Present |
| `sub` | `NisoSts::Sub` | Present |
| `sup` | `NisoSts::Sup` | Present |
| `monospace` | `NisoSts::Monospace` | Present |
| `underline` | `NisoSts::Underline` | Present |
| `strike` | `NisoSts::Strike` | Present |
| `overline` | `NisoSts::Overline` | Present |
| `roman` | `NisoSts::Roman` | Present |
| `sans-serif` | `NisoSts::SansSerif` | Present |
| `ext-link` | `NisoSts::ExtLink` | Present |
| `xref[@rid][@ref-type]` | `TbxIsoTml::Xref` | Present |
| `std` | `Std` | Present |
| `std-ref` | `StdRef` | Present |
| `styled-content` | `StyledContent` | Present |
| `inline-formula` | `InlineFormula` | Present |
| `fn` | `TbxIsoTml::Fn` | Present |
| `break` | `Break` | Present |
| `target` | `Target`, mapped in `Paragraph` (lib/sts/iso_sts/paragraph.rb:88, lib/sts/niso_sts/paragraph.rb:76; sts-ruby commit 7fc8f84, released in sts 0.6.15) | Mapped |
| `named-content` | `NamedContent`, mapped in `Paragraph` (lib/sts/iso_sts/paragraph.rb:89, lib/sts/niso_sts/paragraph.rb:77; sts-ruby commit 7fc8f84, released in sts 0.6.15) | Mapped |
| `graphic` (inline) | `Graphic` | Present |
| `mml:math` | `Mathml2::Math` | Present |

## Critical Ordering Concern

The **#1 issue** for round-trip fidelity is element ordering. STS XML has mixed content:
```xml
<p>This is <bold>important</bold> text with <xref rid="tab_1">Table 1</xref>.</p>
```

Without proper ordered/mixed content support, the text nodes, bold, and xref would lose their interleaving.

**Elements requiring ordered mixed content**:
- `Paragraph` — uses `mixed_content` ✓
- `MixedCitation` — needs verification
- `StyledContent` — needs verification
- `Caption` — needs verification
- `Bold`, `Italic`, etc. — needs verification
- `Title` — needs verification
- `Sec` — needs verification (interleaved label, title, p, list, sec...)

## Execution Order

1. Set up test harness with all reference files
2. Run round-trips, capture all failures
3. For each failure: identify the missing/wrong model attribute
4. Fix the model
5. Re-run until all pass

## Status (2026-11-20)

CLOSED on the card's own scope, with one dependency follow-up outside this repo.

- Execution order (harness, run, fix, rerun): 17 of 17 reference files round-trip in sts-ruby main (34 examples, 0 failures), as recorded under P3-001.
- The 14 "Mapped" rows: every `lib/sts/...rb:LINE` reference in this card was read in sts-ruby origin/main (da0c5e6) and in the installed sts 0.6.14 gem; all 14 lines are the `map_element` for the named element, in both. Command: `grep -o 'lib/sts/[a-z_/]*\.rb:[0-9]*' <this card> | sort -u`, then `git show origin/main:<file> | sed -n <line>p`.
- The 2 gaps (`target`, `named-content` in `Paragraph`): mapped in sts-ruby origin/main (da0c5e6): lib/sts/iso_sts/paragraph.rb:88-89 and lib/sts/niso_sts/paragraph.rb:76-77, commit 7fc8f84. NOT in a release: `git merge-base --is-ancestor 7fc8f84 v0.6.14` fails and `git tag --contains da0c5e6` lists no tag; the installed sts 0.6.14 (the version `metanorma-iso.gemspec` allows, `~> 0.6.14`) has no such mapping and drops both on a round trip: `Sts::IsoSts::Standard.from_xml('<standard><body><sec><p>a <named-content content-type="x">nc</named-content> <target id="t1"/> b</p></sec></body></standard>').to_xml` yields `<p>a   b</p>`.
- Remaining outside this card: a sts release that includes 7fc8f84, then a dependency bump here (not done: no version bumps in a feature branch). The converter does not emit `target` or `named-content` today, so no output of this repo is affected.

## Status (2026-12-02)

DONE. Both mapping gaps shipped and consumed; verification green on both sides.

- Mapping: metanorma/sts-ruby PR #73 merged to main (da0c5e6): 7fc8f84 maps `target` + `named-content` inside paragraphs (lib/sts/iso_sts/paragraph.rb:88-89, lib/sts/niso_sts/paragraph.rb:76-77), and 3788bf3 extends both elements to every inline parent the XSDs allow (87 IsoSts/NisoSts classes), fixes repeated `named-content` collapsing in IsoSts Label/Term, and nests content in `NamedContent`.
- Release: sts 0.6.15 (tag v0.6.15, rubygems 0.6.15 latest, GitHub Release published 2026-11-20 by github-actions[bot]). Released-gem probe: `Sts::IsoSts::Standard` and `Sts::NisoSts::Standard` both keep `<target>` and `<named-content>` on a parse→emit round trip.
- Consumer: metanorma-iso `5cbb0e1d` ("chore(deps): require sts ~> 0.6.15"), shipped in v3.5.40.
- Round-trip verdict (fresh clone at origin/main 0a0b137, private reference fixtures restored): 362 examples, 0 failures — 34 reference-doc round trips (17 files) plus the focused specs added with the mapping (322 inline_named_content + 6 paragraph_inline_elements examples).
- STS-lane verdict (metanorma-iso spec/sts against the released 0.6.15): 730 examples, 0 failures.
