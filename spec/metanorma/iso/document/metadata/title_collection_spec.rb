# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Iso::Document::Metadata::TitleCollection do
  it "returns nil for a missing language instead of raising" do
    collection = described_class.new
    expect(collection.for_language("en")).to be_nil
  end
end

RSpec.describe Metanorma::Iso::Document::Metadata::IsoLocalizedTitle do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/iso">
        <bibdata>
          <title language="en" type="title-main">Widgets</title>
          <title language="en" type="title-complementary">Where to start</title>
        </bibdata>
      </metanorma>
    XML
  end
  let(:title) { Metanorma::Iso::Document::Root.from_xml(xml).bibdata.title_for("en") }

  it "joins the complementary title to the main title" do
    expect(title.to_s).to eq("Widgets — Where to start")
  end
end
