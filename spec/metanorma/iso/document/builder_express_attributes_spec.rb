# frozen_string_literal: true

require "spec_helper"
require "metanorma"
require "ceradoc"

RSpec.describe "Metanorma::Iso::Document::Builder express clause attributes" do
  HEADER = <<~ADOC.freeze
    = Express attribute test document
    :docnumber: 99999
    :title-main-en: Express attribute test document
    :doctype: international-standard
    :docstage: 60
    :docsubstage: 60
    :language: en
    :technical-committee-number: 184
    :technical-committee: Automation systems and integration
    :mn-document-class: iso
  ADOC

  def build_source(body)
    document = Metanorma::Document::Builder::Source.parse(
      "#{HEADER}\n#{body}", format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    converter = Metanorma::Document::Builder::FlavorConverter.for(:iso, node)
    Metanorma::Document::Builder.build(
      document, root_class: Metanorma::Iso::Document::Root,
                converter: converter, node: node,
    )
  end

  it "carries the authored level attribute of an express clause into the model" do
    root = build_source(<<~ADOC)
      [[scope]]
      == Scope

      Scope text.

      [[representation_schema]]
      [type="express"]
      == representation_schema

      Intro.

      [[representation_schema.types]]
      [level=3,type=express]
      === representation_schema type definitions

      Type body.
    ADOC

    clause = root.sections.clause.find do |item|
      item.anchor == "representation_schema"
    end
    nested = clause.clause.find do |item|
      item.anchor == "representation_schema.types"
    end

    expect(nested.type).to eq("express")
    expect(nested.level).to eq("3")
    expect(nested.to_xml).to include('level="3"')
  end

  it "carries the type of an appendix annex into the model" do
    root = build_source(<<~ADOC)
      [[annex_expg]]
      [type=express]
      [appendix,obligation=informative]
      == EXPRESS-G diagrams

      Diagram text.
    ADOC

    annex = root.annex.first
    expect(annex.anchor).to eq("annex_expg")
    expect(annex.type).to eq("express")
    expect(annex.obligation).to eq("informative")
    expect(annex.to_xml).to include('type="express"')
  end

  it "ignores comment lines in a terms section" do
    root = build_source(<<~ADOC)
      [[defns]]
      == Terms and definitions

      // TODO: the term source comment

      [[term_1]]
      === activity

      Definition text.
    ADOC

    terms = root.sections.terms.first
    expect(terms).not_to be_nil
    expect(terms.to_xml).to include("activity")
  end
end
