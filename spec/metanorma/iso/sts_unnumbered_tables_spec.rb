# frozen_string_literal: true

require_relative "../../sts/spec_helper"

RSpec.describe Metanorma::Iso::Sts do
  let(:attributes) { 'unnumbered="true"' }
  let(:name) { "" }
  let(:language) { "en" }
  let(:sts) { described_class.convert(xml) }
  let(:table) { Nokogiri::XML(sts).at_xpath("//front/sec/table-wrap") }

  def xml
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata>
          <title language="#{language}" type="main">Voting</title>
          <docidentifier>IEC 1:2025</docidentifier>
          <language>#{language}</language>
        </bibdata>
        <preface>
          <foreword id="fw"><title>Foreword</title>
            <table id="voting" #{attributes}>
              #{name}
              <thead><tr><th>FDIS</th><th>Report on voting</th></tr></thead>
              <tbody><tr><td>1/1/FDIS</td><td>1/2/RVD</td></tr></tbody>
            </table>
          </foreword>
        </preface>
        <sections><clause id="scope" type="scope"><title>Scope</title><p>Text.</p></clause></sections>
      </metanorma>
    XML
  end

  def findings
    Metanorma::Iso::Sts::Validator.new.validate(sts).errors.select do |error|
      error.rule_id == "iso-gdg-6.2.2-1"
    end
  end

  %w[en fr].each do |lang|
    context "with the #{lang} foreword voting table" do
      let(:language) { lang }

      it "preserves the explicit classification and accepts an unlabelled table", :aggregate_failures do
        expect(table["specific-use"]).to eq("unnumbered")
        expect(table.xpath("./label | ./caption")).to be_empty
        expect(table.xpath("./table/tbody/tr/td").map(&:text))
          .to eq(["1/1/FDIS", "1/2/RVD"])
        expect(findings).to be_empty
      end
    end
  end

  context "with a named unnumbered table" do
    let(:name) { "<name>Voting documents</name>" }

    it "keeps the caption without requiring a label", :aggregate_failures do
      expect(table.at_xpath("./caption/title").text).to eq("Voting documents")
      expect(table.xpath("./label")).to be_empty
      expect(findings).to be_empty
    end
  end

  ["", 'unnumbered="false"'].each do |attrs|
    context "with no true unnumbered flag (#{attrs.inspect})" do
      let(:attributes) { attrs }

      it "still rejects an unlabelled table, even in the foreword", :aggregate_failures do
        expect(table["specific-use"]).to be_nil
        expect(findings.map(&:message)).to include(/formal table carries a <label>/)
      end
    end
  end

  context "with a numbered table" do
    let(:attributes) { 'autonum="1"' }
    let(:name) { "<name>Voting documents</name>" }

    it "accepts its label and caption", :aggregate_failures do
      expect(table["specific-use"]).to be_nil
      expect(table.at_xpath("./label").text.tr("\u00a0", " ")).to eq("Table 1")
      expect(findings).to be_empty
    end

    context "without a caption" do
      let(:name) { "" }

      it "still requires a caption for the formal table" do
        expect(findings.map(&:message)).to include(/formal table carries its designation/)
      end
    end
  end
end
