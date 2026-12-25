# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Iso::Document::Metadata::TitleCollection do
  it "returns nil for a missing language instead of raising" do
    collection = described_class.new
    expect(collection.for_language("en")).to be_nil
  end
end

RSpec.describe "ISO document titles" do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata>
          <title language="en" type="title-main">Widgets</title>
          <title language="en" type="title-complementary">Where to start</title>
        </bibdata>
      </metanorma>
    XML
  end
  let(:bibdata) { Metanorma::Iso::Document::Root.from_xml(xml).bibdata }

  it "keeps the title components as Relaton titles" do
    expect(bibdata).to be_a(Relaton::Iso::ItemData)
    expect(bibdata.title.map { |title| [title.type, title.language, title.content] }).to eq(
      [["title-main", "en", "Widgets"], ["title-complementary", "en", "Where to start"]],
    )
  end
end
