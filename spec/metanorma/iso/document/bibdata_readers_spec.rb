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

  describe "Metanorma::Iso::Document::Committee" do
    def committee_item(subdivisions_xml, duplicate_committee: false)
      committee = <<~XML
        <contributor>
          <role type="author"><description>committee</description></role>
          <organization>
            <name>International Organization for Standardization</name>
            #{subdivisions_xml}
          </organization>
        </contributor>
      XML
      Relaton::Iso::Bibdata.from_xml(<<~XML)
        <bibdata type="standard">
          #{committee}
          #{duplicate_committee ? committee : ""}
          <contributor>
            <role type="author"><description>secretariat</description></role>
            <organization>
              <name>International Organization for Standardization</name>
              <subdivision type="Secretariat"><name>SAC</name></subdivision>
            </organization>
          </contributor>
        </bibdata>
      XML
    end

    let(:full_subdivisions) do
      <<~XML
        <subdivision type="Technical committee">
          <name>Food products</name>
          <identifier>TC 34</identifier>
          <identifier type="full">TC 34/SC 4/WG 4</identifier>
        </subdivision>
        <subdivision type="Subcommittee">
          <name>Cereals and pulses</name>
          <identifier>SC 4</identifier>
        </subdivision>
        <subdivision type="Workgroup">
          <name>Amylose in rice</name>
          <identifier>WG 4</identifier>
        </subdivision>
      XML
    end

    it "reads the committee chain from a subdivision's full identifier" do
      item = committee_item(full_subdivisions)

      expect(Metanorma::Iso::Document::Committee.chain(item))
        .to eq("TC 34/SC 4/WG 4")
    end

    it "joins the subdivision identifiers when no full identifier spells the chain" do
      item = committee_item(<<~XML)
        <subdivision type="Technical committee">
          <name>Food products</name>
          <identifier>TC 34</identifier>
        </subdivision>
        <subdivision type="Subcommittee">
          <name>Cereals and pulses</name>
          <identifier>SC 4</identifier>
        </subdivision>
      XML

      expect(Metanorma::Iso::Document::Committee.chain(item)).to eq("TC 34/SC 4")
    end

    it "keeps one chain when the same committee contributor is listed twice" do
      item = committee_item(full_subdivisions, duplicate_committee: true)

      expect(Metanorma::Iso::Document::Committee.chain(item))
        .to eq("TC 34/SC 4/WG 4")
    end

    it "reads the secretariat name" do
      item = committee_item(full_subdivisions)

      expect(Metanorma::Iso::Document::Committee.secretariat(item)).to eq("SAC")
    end

    it "returns nil for an item without committee or secretariat contributors" do
      empty = Relaton::Bib::ItemData.new

      expect(Metanorma::Iso::Document::Committee.chain(empty)).to be_nil
      expect(Metanorma::Iso::Document::Committee.secretariat(empty)).to be_nil
    end
  end
end
