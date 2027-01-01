# frozen_string_literal: true

require "spec_helper"
require "metanorma"

RSpec.describe "ISO model comment-split ordered lists" do
  def build_model(adoc)
    document = Metanorma::Document::Builder::Source.parse(
      adoc, format: :asciidoc, resolve_includes: false,
    )
    node = Metanorma::Document::Builder::Attributes.from_document(document)
    converter = Metanorma::Document::Builder::FlavorConverter.for(:iso, node)
    root_class = Metanorma::Document::Builder.root_class_for(:iso)
    Metanorma::Document::Builder.build(
      document, root_class: root_class, converter: converter, node: node,
    )
  end

  def clause(root)
    root.sections.clause.find do |c|
      c.title&.text.to_s.include?("Clause 1")
    end
  end

  def context(root)
    state = Metanorma::Iso::Validation::ConverterState.new(document: "spec")
    Metanorma::Iso::Validation::Context.new(
      root: root, log: nil, state: state, shared: nil,
    )
  end

  let(:root) do
    build_model(<<~ADOC)
      = Document title
      :docnumber: 1000
      :language: en
      :doctype: international-standard
      :docstage: 60
      :docsubstage: 60
      :copyright-year: 2026
      :copyright-holder: ISO
      :technical-committee: Test
      :technical-committee-type: TC
      :secretariat: ISO
      :mn-document-class: iso
      :no-isobib:

      == Clause 1

      Intro sentence:

      . first

      // a comment between bullets

      . second
    ADOC
  end

  it "parses a comment-flanked list as one ordered list" do
    expect(Array(clause(root).ordered_lists).size).to eq(1)
  end

  it "raises no list-count or list-precedence style warning" do
    expect(Array(clause(root).ordered_lists).size).to eq(1)
    rules = [Metanorma::Iso::Validation::Rules::ListCountRule,
             Metanorma::Iso::Validation::Rules::ListPunctuationRule]
    issues = rules.flat_map { |klass| klass.new.check(context(root)) }

    expect(issues.map(&:code)).to eq([])
  end
end
