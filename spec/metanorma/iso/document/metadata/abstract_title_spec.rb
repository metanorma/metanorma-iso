# frozen_string_literal: true

require "bundler/setup"
require "metanorma/iso/document"

RSpec.describe Metanorma::Iso::Document::Metadata::AbstractTitle do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/iso">
        <bibdata>
          <title language="en" type="main">M<sup>3</sup>AAWG <em>Sender</em> Guide</title>
          <title language="en" type="title-main">Plain title</title>
        </bibdata>
      </metanorma>
    XML
  end
  let(:titles) do
    Metanorma::Iso::Document::Root.from_xml(xml).bibdata.titles.items
  end
  let(:main) { titles.find { |t| t._type == "main" } }

  it "keeps the inline element text in value" do
    expect(main.value).to eq("M3AAWG Sender Guide")
  end

  it "exposes the superscript as a typed child" do
    expect(main.sup.size).to eq(1)
  end

  it "exposes the emphasis as a typed child" do
    expect(main.em.size).to eq(1)
  end

  it "keeps a plain title as a plain string" do
    expect(titles.find { |t| t._type == "title-main" }.value)
      .to eq("Plain title")
  end

  it "round-trips the inline markup" do
    expect(Metanorma::Iso::Document::Root.from_xml(xml).bibdata.to_xml).to include("<sup>3</sup>")
  end
end
