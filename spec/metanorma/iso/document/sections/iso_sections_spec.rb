# frozen_string_literal: true

require "bundler/setup"
require "metanorma/iso/document"

RSpec.describe Metanorma::Iso::Document::Sections::IsoSections do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/iso">
        <sections>
          <terms id="t1"><title>Cats</title></terms>
          <terms id="t2"><title>Dogs</title></terms>
          <terms id="t3"><title>Birds</title></terms>
        </sections>
      </metanorma>
    XML
  end
  let(:sections) { Metanorma::Iso::Document::Root.from_xml(xml).sections }

  it "keeps every sibling terms section" do
    expect(sections.terms.map(&:id)).to eq(%w[t1 t2 t3])
  end

  it "keeps the sibling terms sections in the round trip" do
    expect(sections.to_xml.scan("<terms").size).to eq(3)
  end
end
