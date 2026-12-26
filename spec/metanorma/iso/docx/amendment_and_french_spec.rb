# frozen_string_literal: true

require_relative "spec_helper"
require "tmpdir"

RSpec.describe Metanorma::Iso::Docx::Adapter, "#convert" do # rubocop:disable RSpec/SpecFilePathFormat
  def parts_for(input, *parts, template: :dis, language: nil)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "rice.docx")
      build_adapter(template: template, language: language).convert(input, path)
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

    let(:cover_text) do
      cover = document.xpath("//body/p").take_while { |p| !p.at_xpath("pPr/sectPr") }
      cover.map { |p| p.xpath(".//t").map(&:text).join.tr("\u00a0", " ") }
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
      expect(cover_text).to include(a_string_starting_with("AMENDMENT 1: Mass fraction of extraneous matter"))
    end

    it "prints the French amendment title as a separate cover line" do
      expect(cover_text).to include(a_string_starting_with("AMENDEMENT 1: Fraction massique de matière étrangère"))
    end

    it "centres the heading of the annex it adds" do
      heading = document.xpath("//p").find do |para|
        para.xpath(".//t").map(&:text).join.tr("\u00a0", " ").start_with?("Annex E(normative)")
      end
      expect(heading.at_xpath("pPr/jc")&.[]("val")).to eq("center")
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

    # The simple template's front matter uses parts 3/4 and its body uses 5/6.
    let(:footer_texts) do
      parts = (3..6).map { |number| "word/footer#{number}.xml" }
      parts_for(xml, *parts, template: :simple, language: "fr").map { |footer| footer.xpath("//p//t").map(&:text).join }
    end

    it "keeps the French caption and cancels the simple template's English numbering", :aggregate_failures do
      doc = parts_for(xml, "word/document.xml", template: :simple).first
      caption = doc.at_xpath("//p[pPr/pStyle[@val='Tabletitle']]")
      expect(caption.xpath(".//t").map(&:text).join.tr("\u00a0", " ")).to eq("Tableau 1 — Défauts")
      expect(caption.at_xpath("pPr/numPr/numId")&.[]("val")).to eq("0")
    end

    # Relaton lists the item languages without a "current" marker: the
    # rendering language is the compile's, passed to the adapter.
    it "renders the copyright statement property in the compile language" do
      properties = parts_for(xml, "docProps/custom.xml", language: "fr").first
      expect(properties.at_xpath("//property[@name='copyright-statement']").text).to eq("Tous droits réservés")
    end

    it "prints the French rights notice in the odd and even running footers", :aggregate_failures do
      expect(footer_texts).to all(include("Tous droits réservés"))
      expect(footer_texts.join).not_to include("All rights reserved")
    end
  end
end
