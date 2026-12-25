# frozen_string_literal: true

require "spec_helper"
require "metanorma/iso/document"

# The Relaton ISO item is the document's bibliographic record. A
# serialized document may carry several entries for one datum (the
# machine value and a localized display form); the readers pick the one
# that carries the datum.
RSpec.describe "Relaton ISO bibdata readers" do
  let(:bibdata) do
    Relaton::Iso::Bibdata.from_xml(<<~XML)
      <bibdata type="standard">
        <docidentifier type="ISO" primary="true">ISO 17301-1</docidentifier>
        <status>
          <stage abbreviation="DIS" language="">40</stage>
          <stage abbreviation="DIS" language="en">Draft International Standard</stage>
          <substage>00</substage>
        </status>
        <edition language="">2</edition>
        <edition language="en">second edition</edition>
        <ext>
          <doctype language="">international-standard</doctype>
          <doctype language="en">International Standard</doctype>
        </ext>
      </bibdata>
    XML
  end

  it "reads the doctype code beside the display form" do
    expect(Metanorma::Iso::Document::Doctype.code(bibdata))
      .to eq("international-standard")
  end

  it "reads the numeric stage beside the localized name" do
    stage = Metanorma::Iso::Document::Stage.of(bibdata)

    expect(stage.content).to eq("40")
    expect(stage.abbreviation).to eq("DIS")
  end

  it "reads the written edition beside the edition number" do
    expect(Metanorma::Iso::Document::Edition.display(bibdata))
      .to eq("Second edition")
  end

  it "derives the ordinal edition from a numeric edition alone" do
    edition = Relaton::Bib::ItemData.new(
      edition: Relaton::Bib::Edition.new(content: "3"),
    )

    expect(Metanorma::Iso::Document::Edition.display(edition))
      .to eq("Third edition")
  end

  it "returns nil for an item without a doctype, stage or edition" do
    empty = Relaton::Bib::ItemData.new

    expect(Metanorma::Iso::Document::Doctype.code(empty)).to be_nil
    expect(Metanorma::Iso::Document::Stage.of(empty)).to be_nil
    expect(Metanorma::Iso::Document::Edition.display(empty)).to be_nil
  end
end
