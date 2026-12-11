# frozen_string_literal: true

require "bundler/setup"
require "metanorma/document"
require "metanorma-iso"
require "metanorma/iso/document"
require "metanorma/iso/html"

# A bibliography can group its reference lists in clauses
# (bibliography > clause > references, as JIS does). Only reference
# lists directly under <bibliography> reached the HTML.
RSpec.describe Metanorma::Iso::Html::Renderer do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata>
          <title language="en" type="main">Invented sample title</title>
          <docidentifier>TST 1</docidentifier>
          <language>en</language>
        </bibdata>
        <sections>
          <clause id="c" displayorder="1"><title>Scope</title><p>Body text.</p></clause>
        </sections>
        <bibliography>
          <clause id="bib" displayorder="2">
            <fmt-title depth="1">Bibliography</fmt-title>
            <references id="bib-a" normative="false">
              <fmt-title depth="2">Widget standards</fmt-title>
              <bibitem id="ref1" type="standard">
                <formattedref>Invented widget handbook</formattedref>
                <docidentifier type="TST">TST 99</docidentifier>
                <biblio-tag>[1] TST 99, </biblio-tag>
              </bibitem>
            </references>
          </clause>
        </bibliography>
      </metanorma>
    XML
  end
  let(:html) do
    root = Metanorma::Iso::Document::Root.from_xml(xml)
    described_class.new.generate_full_document(root)
  end

  it "renders the reference lists grouped in a bibliography clause" do
    expect(html).to include("Widget standards")
      .and include("Invented widget handbook")
  end
end
