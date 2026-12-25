# frozen_string_literal: true

require_relative "spec_helper"
require_relative "../../../support/header_footer_refs_helper"

RSpec.describe "ISO DOCX running headers and footers" do # rubocop:disable RSpec/DescribeClass
  include HeaderFooterRefsHelper

  let(:input) do
    minimal_iso_xml(<<~XML)
      <bibdata>
        <docidentifier type="iso-with-lang">ISO 123:2025(en)</docidentifier>
        <version>2025-01-01</version>
        <language>en</language>
        <copyright><from>2025</from></copyright>
      </bibdata>
      <sections/>
    XML
  end

  let(:header) { "ISO 123:2025(en) (draft 2025-01-01)" }
  let(:copyright) { "© ISO 2025 – All rights reserved" }
  let(:running_parts) do
    { %w[header even] => [header], %w[header default] => [header],
      %w[footer even] => ["PAGE", copyright], %w[footer default] => [copyright, "PAGE"] }
  end

  def part_lines(zip, refs)
    refs.transform_values do |target, _|
      part = Nokogiri::XML(zip.read("word/#{target}"))
      part.xpath("//w:t | //w:instrText").map do |node|
        node.name == "instrText" ? node.text.split.first : node.text
      end
    end
  end

  def with_package(template, &block)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "running.docx")
      build_adapter(template: template).convert(input, path)
      Zip::File.open(path, &block)
    end
  end

  def cover_parts(template)
    return { %w[header even] => [], %w[footer even] => [], %w[footer default] => [] } if template == :dis

    { %w[header even] => [header], %w[footer even] => ["PAGE", copyright],
      %w[footer default] => [copyright] }
  end

  def expect_alternating_pages(zip)
    settings = Nokogiri::XML(zip.read("word/settings.xml"))
    flag = settings.at_xpath("//w:evenAndOddHeaders[not(@w:val) or @w:val='true' or @w:val='1' or @w:val='on']")
    expect(flag).not_to be_nil
    sections = Nokogiri::XML(zip.read("word/document.xml")).xpath("//w:sectPr")
    expect(sections[1].at_xpath("w:pgNumType/@w:fmt").value).to eq("lowerRoman")
    expect(sections[2].at_xpath("w:pgNumType/@w:start").value).to eq("1")
  end

  %i[simple dis].each do |template|
    it "uses the #{template} cover and alternates numbered pages in front and body", :aggregate_failures do
      with_package(template) do |zip|
        expect_alternating_pages(zip)
        sections = template_part_references(zip).map { |refs| part_lines(zip, refs) }
        expect(sections).to eq([cover_parts(template), running_parts, running_parts])
      end
    end
  end

  context "with a published amendment" do
    let(:input) do
      minimal_iso_xml(<<~XML)
        <bibdata>
          <title type="title-main" language="en">Rice</title>
          <title type="title-main" language="fr">Riz</title>
          <title type="title-amendment-prefix" language="fr">AMENDEMENT 1</title>
          <title type="title-amd" language="fr">Fraction massique</title>
          <language>en</language>
          <status><stage>60</stage></status>
          <copyright><from>2025</from></copyright>
          <keyword><vocab>rice</vocab></keyword>
          <ext><doctype>amendment</doctype><ics><code>67.060</code></ics></ext>
        </bibdata>
        <sections/>
      XML
    end

    def cover_text(zip)
      document = Nokogiri::XML(zip.read("word/document.xml"))
      cover = document.xpath("//w:body/w:p").take_while { |p| !p.at_xpath("w:pPr/w:sectPr") }
      cover.map(&:text)
    end

    def expect_pricing_footer(zip)
      refs = template_part_references(zip)
      expect(refs.size).to eq(4)
      lines = ["ICS 67.060", "Descriptors: rice", "Price based on ", "NUMPAGES", " pages", copyright]
      expect(part_lines(zip, refs.last)).to eq(%w[footer even] => lines, %w[footer default] => lines)
    end

    it "keeps the translated amendment on the cover and prices the last page", :aggregate_failures do
      with_package(:dis) do |zip|
        expect(cover_text(zip)).to include("Riz", "AMENDEMENT 1: Fraction massique")
        expect_pricing_footer(zip)
      end
    end

    context "when another flavor uses the adapter" do
      let(:input) { super().sub("<metanorma ", '<metanorma flavor="iec" ') }

      it "has no ISO pricing page" do
        with_package(:dis) { |zip| expect(template_part_references(zip).size).to eq(3) }
      end
    end
  end
end
