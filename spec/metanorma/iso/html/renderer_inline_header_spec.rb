# frozen_string_literal: true

require "bundler/setup"
require "metanorma/document"
require "metanorma-iso"
require "metanorma/iso/document"
require "metanorma/iso/html"
require_relative "../../../support/moxml_trees"

RSpec.describe Metanorma::Iso::Html::Renderer, :aggregate_failures do
  let(:inline_header) { 'inline-header="true"' }
  let(:title) { '<span class="fmt-caption-label">1.1</span> Inline title' }
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata>
          <title language="en" type="main">Sample</title>
          <docidentifier>TST 1</docidentifier>
          <language>en</language>
        </bibdata>
        <sections>
          <clause id="parent">
            <fmt-title>1 Parent</fmt-title>
            <clause id="inline" #{inline_header}>
              <fmt-title>#{title}</fmt-title>
              <p>First paragraph.</p>
              <p>Second paragraph.</p>
            </clause>
          </clause>
        </sections>
      </metanorma>
    XML
  end
  let(:html) do
    root = Metanorma::Iso::Document::Root.from_xml(xml)
    moxml_html(described_class.new.generate_full_document(root))
  end
  let(:clause) { html.at_css("div#inline") }

  # The engine runs an inline-header title into the head of the first body
  # paragraph (the isodoc HTML layout), in bold, with no heading of its own.
  it "renders the formatted title in bold inline at the head of the first paragraph" do
    expect(clause.element_children.map(&:name)).to eq(%w[p p])
    expect(clause.at_css("p span.inline-header > b").text).to eq("1.1 Inline title")
    expect(clause.at_css("p span.inline-header > b > span.caption-label").text).to eq("1.1")
    expect(clause.css("p").map(&:text)).to eq(["1.1 Inline title\u00A0First paragraph.",
                                               "Second paragraph."])
  end

  it "omits the inline clause from the TOC while keeping its parent" do
    expect(html.css('a[href="#inline"]')).to be_empty
    expect(html.css('a[href="#parent"]')).not_to be_empty
  end

  context "with a number-only formatted title" do
    let(:title) do
      '<span class="fmt-caption-label">1<span class="fmt-autonum-delim">.</span>1</span>'
    end

    it "keeps the number and delimiter inline without a heading or TOC entry" do
      expect(clause.element_children.map(&:name)).to eq(%w[p p])
      expect(clause.at_css("p span.inline-header > b").text).to eq("1.1")
      expect(clause.at_css("p span.number-delim").text).to eq(".")
      expect(html.css('a[href="#inline"]')).to be_empty
    end
  end

  shared_examples "a block heading" do
    it "renders a heading and includes the clause in the TOC" do
      expect(clause.element_children.map(&:name)).to eq(%w[h2 p p])
      expect(clause.at_css("h2").text).to eq("1.1 Inline title")
      expect(html.css('a[href="#inline"]')).not_to be_empty
    end
  end

  context "with inline-header explicitly false" do
    let(:inline_header) { 'inline-header="false"' }

    it_behaves_like "a block heading"
  end

  context "without inline-header" do
    let(:inline_header) { "" }

    it_behaves_like "a block heading"
  end
end
