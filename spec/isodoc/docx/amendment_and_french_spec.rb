# frozen_string_literal: true

require_relative "spec_helper"
require "tmpdir"

RSpec.describe IsoDoc::Iso::Docx::Adapter, "#convert" do # rubocop:disable RSpec/SpecFilePathFormat
  def parts_for(input, *parts, template: :dis)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "rice.docx")
      build_adapter(template: template).convert(input, path)
      Zip::File.open(path) do |zip|
        parts.map { |part| Nokogiri::XML(zip.read(part)).remove_namespaces! }
      end
    end
  end

  context "with the rice amendment" do
    let(:document) do
      source = "spec/fixtures/samples/amendment/document-en.damd.presentation.xml"
      parts_for(source, "word/document.xml").first
    end

    it "scales both 200-pixel pictures to their original aspect ratios" do
      sizes = document.xpath("//inline/extent").map { |e| [e["cx"].to_i, e["cy"].to_i] }
      width = 200 * 9525
      expect(sizes).to eq([[width, (width * 615.0 / 420).round],
                           [width, (width * 577.0 / 609).round]])
    end

    it "keeps the replacement paragraphs in body text without clause numbers" do
      paragraphs = document.xpath("//p").select do |para|
        para.xpath(".//t").map(&:text).join.start_with?("Annex E gives", "A.2.1 Sample divider")
      end
      expect(paragraphs.map { |p| p.at_xpath("pPr/pStyle")["val"] }).to eq(%w[BodyText BodyText])
    end

    it "prints the primary amendment title on the cover" do
      cover = document.xpath("//p").take_while { |p| p.at_xpath("pPr/pStyle")&.[]("val") != "MainTitle1" }
      text = cover.flat_map { |p| p.xpath(".//t").map(&:text) }.join.tr("\u00a0", " ")
      expect(text).to include("AMENDMENT 1: Mass fraction of extraneous matter")
    end
  end

  context "with French presentation XML" do
    let(:xml) do
      minimal_iso_xml(<<~XML)
        <bibdata><language>en</language><language current="true">fr</language></bibdata>
        <sections><clause id="c"><title>Riz</title>
          <table id="t" autonum="1">
            <fmt-name><span class="fmt-caption-label"><span class="fmt-element-name">Tableau</span> <semx element="autonum" source="t">1</semx></span><span class="fmt-caption-delim"> — </span><semx element="name">Défauts</semx></fmt-name>
            <tbody><tr><td><p>Riz</p></td></tr></tbody>
          </table>
        </clause></sections>
      XML
    end

    it "keeps the French caption and cancels the simple template's English numbering", :aggregate_failures do
      doc = parts_for(xml, "word/document.xml", template: :simple).first
      caption = doc.at_xpath("//p[pPr/pStyle[@val='Tabletitle']]")
      expect(caption.xpath(".//t").map(&:text).join.tr("\u00a0", " ")).to eq("Tableau 1 — Défauts")
      expect(caption.at_xpath("pPr/numPr/numId")&.[]("val")).to eq("0")
    end

    it "uses the current French language for the copyright statement property" do
      properties = parts_for(xml, "docProps/custom.xml").first
      expect(properties.at_xpath("//property[@name='copyright-statement']").text).to eq("Tous droits réservés")
    end
  end
end
