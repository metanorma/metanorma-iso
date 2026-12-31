# frozen_string_literal: true

require "spec_helper"
require "metanorma"
require "ceradoc"

RSpec.describe Metanorma::Iso::Document::Builder do
  HEADER = <<~ADOC.freeze
    = Amendment test document
    :docnumber: 99999
    :title-main-en: Amendment test document
    :doctype: international-standard
    :docstage: 60
    :docsubstage: 60
    :language: en
    :technical-committee-number: 184
    :technical-committee: Automation systems and integration
    :mn-document-class: iso
  ADOC

  def build_source(body, extra_header: "")
    document = Metanorma::Document::Builder::Source.parse(
      "#{HEADER}#{extra_header}\n\n#{body}", format: :asciidoc,
      resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    converter = Metanorma::Document::Builder::FlavorConverter.for(:iso, node)
    Metanorma::Document::Builder.build(
      document, root_class: Metanorma::Iso::Document::Root,
                converter: converter, node: node,
    )
  end

  def text_of(model)
    Metanorma::Document::PlainText.call(model)
  end

  describe "foreword" do
    it "builds the preamble titled Foreword as the document foreword" do
      root = build_source(<<~ADOC)
        .Foreword
        ISO foreword text.

        More foreword text.

        == Scope

        Scope text.
      ADOC

      foreword = root.preface.foreword.first
      expect(text_of(foreword.title)).to eq("Foreword")
      expect(foreword.paragraphs.map { |p| text_of(p) })
        .to eq(["ISO foreword text.", "More foreword text."])
    end

    it "anchors a review annotation opening the preamble in the foreword title" do
      root = build_source(<<~ADOC)
        [reviewer=ISO]
        ****
        * Check the foreword.
        ****

        .Foreword
        ISO foreword text.

        == Scope

        Scope text.
      ADOC

      foreword = root.preface.foreword.first
      annotation = root.annotation_container.annotations.first
      bookmark = Array(foreword.title.bookmark).first
      expect(bookmark).not_to be_nil
      expect(bookmark.anchor).to eq(annotation.from)
      expect(text_of(foreword.title)).to eq("Foreword")
      expect(Array(foreword.paragraphs.first.bookmark)).to be_empty
    end

    it "builds a subsection of a foreword section as its clause" do
      root = build_source(<<~ADOC)
        [.preface]
        == Foreword

        Foreword text.

        === Subsection

        Subsection text.

        == Scope

        Scope text.
      ADOC

      foreword = root.preface.foreword.first
      expect(text_of(foreword.subsection.first.title)).to eq("Subsection")
      expect(text_of(foreword.subsection.first.paragraphs.first))
        .to eq("Subsection text.")
    end

    it "keeps a Foreword titled section declared as a heading clause a clause" do
      root = build_source(<<~ADOC)
        [[cls_12]]
        [heading=clause]
        == Foreword

        The Foreword provides information on:

        == Scope

        Scope text.
      ADOC

      expect(Array(root.preface.foreword)).to be_empty
      clause = root.sections.clause.first
      expect(clause.anchor).to eq("cls_12")
      expect(text_of(clause.title)).to eq("Foreword")
    end
  end

  describe "term entries" do
    it "preserves an authored term anchor and generates term-* for others" do
      root = build_source(<<~ADOC)
        == Terms and definitions

        [[scls_3-1-1]]
        === document

        text

        === standard

        text
      ADOC

      anchors = root.sections.terms.first.term.map(&:anchor)
      expect(anchors).to include("scls_3-1-1")
      expect(anchors).to include("term-standard")
    end

    it "builds an example of a term entry as its termexample" do
      root = build_source(<<~ADOC)
        == Terms and definitions

        === 3.1
        mains power

        primary external source of electrical power for an instrument

        [example]
        ====
        Public or local power grid (AC or DC) or external generator.
        ====

        == Scope

        Scope text.
      ADOC

      term = root.sections.terms.first.term.first
      expect(text_of(term.termexample.first.p.first))
        .to eq("Public or local power grid (AC or DC) or external generator.")
    end

    it "builds an [example] styled paragraph of a term entry as its termexample" do
      root = build_source(<<~ADOC)
        == Terms and definitions

        === 3.1
        mains power

        primary external source of electrical power for an instrument

        [example]
        Public or local power grid (AC or DC) or external generator.

        == Scope

        Scope text.
      ADOC

      term = root.sections.terms.first.term.first
      expect(text_of(term.termexample.first.p.first))
        .to eq("Public or local power grid (AC or DC) or external generator.")
    end

    it "builds a quote block of a term entry as the term's direct quote child" do
      root = build_source(<<~ADOC)
        == Terms and definitions

        === 3.1
        mains power

        primary external source of electrical power for an instrument

        ____
        Quoted wording that introduces a term.
        ____

        == Scope

        Scope text.
      ADOC

      term = root.sections.terms.first.term.first
      expect(term.quote.size).to eq(1)
      expect(text_of(term.quote.first.paragraphs.first))
        .to include("Quoted wording that introduces a term.")
      expect(term.definition.first.verbal_definition.p.map { |p| text_of(p) })
        .to include("primary external source of electrical power for an instrument")
    end

    it "keeps sourcecode and admonition blocks directly on the term" do
      root = build_source(<<~ADOC)
        == Terms and definitions

        === 3.1
        mains power

        primary external source of electrical power for an instrument

        ----
        code sample
        ----

        WARNING: Direct warning text.

        == Scope

        Scope text.
      ADOC

      term = root.sections.terms.first.term.first
      expect(term.sourcecode.size).to eq(1)
      expect(term.admonition.size).to eq(1)
      expect(term.to_xml)
        .to include("<sourcecode", "code sample", "<admonition",
                    "Direct warning text.")
    end

    it "relocates a review annotation of a term entry to the annotation container" do
      root = build_source(<<~ADOC)
        == Terms and definitions

        === 3.1
        mains power

        primary external source of electrical power for an instrument

        [reviewer=ISO]
        ****
        * Preferred term in bold type
        ****

        == Scope

        Scope text.
      ADOC

      annotation = root.annotation_container.annotations.first
      expect(annotation.reviewer).to eq("ISO")
      expect(text_of(annotation.unordered_lists.first))
        .to include("Preferred term in bold type")
    end

    it "mints distinct paragraph ids across term entries" do
      root = build_source(<<~ADOC)
        == Terms and definitions

        === 3.1
        first term

        first definition

        [.source]
        <<iso1,clause 3.1>>, first modification.

        === 3.2
        second term

        second definition

        [.source]
        <<iso2,clause 3.2>>, second modification.

        == Scope

        Scope text.
      ADOC

      terms = root.sections.terms.first.term
      definition_ids = terms.map do |term|
        term.definition.first.verbal_definition.p.first.id
      end
      modification_ids = terms.map do |term|
        term.source.first.modification.p.first.id
      end
      expect(definition_ids.uniq.size).to eq(2)
      expect(modification_ids.uniq.size).to eq(2)
    end
  end

  describe "amendment instructions" do
    it "builds a change clause as an amend with autonumber, description and new content" do
      root = build_source(<<~ADOC)
        [change=modify,locality="clause=4.2.1"]
        == 4.2.1

        autonumber:note[2]

        Designate the existing NOTE as NOTE 1 and add the following new NOTE 2:

        ____
        NOTE: For certain destinations, no differentiation is made.
        ____

        == Scope

        Scope text.
      ADOC

      clause = root.sections.clause.first
      expect(text_of(clause.title)).to eq("4.2.1")
      expect(Array(clause.paragraphs)).to be_empty
      amend = clause.amend
      expect(amend.change).to eq("modify")
      expect([amend.auto_number.first.type, amend.auto_number.first.value])
        .to eq(%w(note 2))
      expect(text_of(amend.description.first.paragraphs.first))
        .to eq("Designate the existing NOTE as NOTE 1 and add the following new NOTE 2:")
      expect(text_of(amend.new_content.first.note.first.content.first))
        .to eq("For certain destinations, no differentiation is made.")
    end

    it "wraps a clause of new content and carries the change attributes" do
      root = build_source(<<~ADOC)
        [change=add,locality="clause=D",path=".",position=after]
        == Annex E

        Add the following new annex after Annex D, before the Bibliography:

        autonumber:clause[E]

        [type=annex]
        === Recommendations relating to storage

        Containers of rice should be handled.

        == Scope

        Scope text.
      ADOC

      amend = root.sections.clause.first.amend
      expect([amend.change, amend.path, amend.position]).to eq(%w(add . after))
      expect([amend.auto_number.first.type, amend.auto_number.first.value])
        .to eq(%w(clause E))
      clause = amend.new_content.first.clause.first
      expect(clause.type).to eq("annex")
      expect(text_of(clause.title))
        .to eq("Recommendations relating to storage")
    end

    it "wraps blocks without quote or clause as the description alone" do
      root = build_source(<<~ADOC)
        [change=modify,locality="clause=2",path="./bibitem[docidentifier = 'ISO 8351-2']"]
        == Clause 2, Normative references

        Replace "ISO 8351-2" with "ISO 8351-2:1994".

        == Scope

        Scope text.
      ADOC

      amend = root.sections.clause.first.amend
      expect(amend.path).to eq("./bibitem[docidentifier = 'ISO 8351-2']")
      expect(Array(amend.new_content)).to be_empty
      expect(text_of(amend.description.first.paragraphs.first))
        .to eq("Replace “ISO 8351-2” with “ISO 8351-2:1994”.")
    end
  end

  describe "repeated section headers" do
    it "keeps a repeated Terms and definitions section as a clause" do
      root = build_source(<<~ADOC)
        == Terms and definitions

        === 3.1
        first term

        first definition

        == Scope

        Scope text.

        == Terms and definitions

        === Purpose or rationale

        Purpose text.
      ADOC

      expect(Array(root.sections.terms).size).to eq(1)
      second = root.sections.clause.find do |clause|
        text_of(clause.title) == "Terms and definitions"
      end
      expect(second).not_to be_nil
      expect(text_of(second.clause.first.title)).to eq("Purpose or rationale")
      expect(text_of(second.clause.first.paragraphs.first))
        .to eq("Purpose text.")
    end
  end

  describe "nested definitions sections" do
    it "builds an Abbreviated terms subclause as a definitions section" do
      root = build_source(<<~ADOC)
        == Language

        Language text.

        === Abbreviated terms

        The use of abbreviated terms shall be consistent.

        == Scope

        Scope text.
      ADOC

      language = root.sections.clause.find do |clause|
        text_of(clause.title) == "Language"
      end
      definitions = Array(language.definitions).first
      expect(definitions).not_to be_nil
      expect(definitions.type).to eq("abbreviated_terms")
      expect(text_of(definitions.title)).to eq("Abbreviated terms")
      expect(text_of(definitions.paragraphs.first))
        .to eq("The use of abbreviated terms shall be consistent.")
    end
  end

  describe "authored anchors and bibliography organizations" do
    it "keeps authored anchors on figures and examples" do
      root = build_source(<<~ADOC)
        == Scope

        Scope text.

        [[figure_1]]
        .Overview
        image::fig1.jpg[]

        [[ex_30-1]]
        ====
        Example text.
        ====
      ADOC

      clause = root.sections.clause.first
      expect(clause.figures.first.anchor).to eq("figure_1")
      expect(clause.examples.first.anchor).to eq("ex_30-1")
    end

    it "keeps the normative references anchor and expands ISO publisher" do
      root = build_source(<<~ADOC, extra_header: ":no-isobib:\n")
        [[cls_2]]
        [bibliography]
        == Normative references

        * [[[ISO_128-30,ISO 128-30]]], ISO 128-30, _Technical drawings_
      ADOC

      references = root.bibliography.references.first
      expect(references.anchor).to eq("cls_2")
      item = Array(references.references).first
      organization = item.contributor.first.organization
      expect(organization.name.first.content)
        .to eq("International Organization for Standardization")
      expect(organization.abbreviation.content).to eq("ISO")
    end
  end
end
