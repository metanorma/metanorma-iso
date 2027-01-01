# frozen_string_literal: true

require "spec_helper"
require "metanorma"
require "ceradoc"

RSpec.describe Metanorma::Iso::Document::Builder do
  HEADER = <<~ADOC.freeze
    = Nested term test document
    :docnumber: 12345
    :title-main-en: Nested term test document
    :doctype: international-standard
    :docstage: 60
    :docsubstage: 60
    :language: en
    :mn-document-class: iso
  ADOC

  def build_source(body)
    document = Metanorma::Document::Builder::Source.parse(
      "#{HEADER}\n\n#{body}", format: :asciidoc,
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

  it "builds term entries nested under a term as nested terms" do
    root = build_source(<<~ADOC)
      == Terms and definitions

      === type-B standard

      generic safety standard

      standard dealing with one safety aspect.

      ==== type-B1 standard

      type-B standard on particular safety aspects.

      ==== type-B2 standard

      type-B standard on safeguards.

      === type-C standard

      machine safety standard
    ADOC

    terms = root.sections.terms.first.term
    expect(terms.map(&:anchor))
      .to eq(%w(term-type-B-standard term-type-C-standard))

    parent = terms.first
    expect(Array(parent.term).map(&:anchor))
      .to eq(%w(term-type-B1-standard term-type-B2-standard))
    expect(text_of(parent.term.first.definition.first.verbal_definition.p.first))
      .to include("type-B standard on particular safety aspects.")
    expect(parent.term.first.anchor).to eq("term-type-B1-standard")
  end
end
