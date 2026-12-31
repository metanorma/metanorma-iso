# frozen_string_literal: true

require_relative "../../../spec_helper"
require "zip"
require "nokogiri"

# Style checks on the DOCX templates the Uniword adapter renders into.
# Kept from the legacy Word spec (word_definition_spacing_spec.rb), whose
# WordConvert and CSS checks went with the legacy converter.
RSpec.describe "DOCX template styles" do # rubocop:disable RSpec/DescribeClass
  let(:ns) { { "w" => "http://schemas.openxmlformats.org/wordprocessingml/2006/main" } }

  def styles(template)
    Zip::File.open(Metanorma::Iso::Docx::Templates.template_path(template)) do |zip|
      Nokogiri::XML(zip.find_entry("word/styles.xml").get_input_stream.read)
    end
  end

  def definition_spacing_before(template)
    xml = styles(template)
    parent = xml.at_xpath("//w:style[@w:styleId='Definition']/w:basedOn", ns)["w:val"]
    ["//w:docDefaults/w:pPrDefault/w:pPr/w:spacing",
     "//w:style[@w:styleId='Definition']/w:pPr/w:spacing",
     "//w:style[@w:styleId='#{parent}']/w:pPr/w:spacing"].map do |path|
      xml.at_xpath(path, ns)&.[]("w:before")
    end
  end

  def copyright_border_colors(template)
    copyright = styles(template).at_xpath("//w:style[@w:styleId='zzCopyright']", ns)
    raise "Missing zzCopyright style in the #{template} template" unless copyright

    copyright.xpath("w:pPr/w:pBdr/*/@w:color", ns).map(&:value).uniq
  end

  %i[simple dis].each do |template|
    it "keeps Definition space-before at zero in the #{template} template" do
      expect(definition_spacing_before(template)).to eq([nil, nil, nil])
    end

    it "leaves the copyright statement unboxed in the #{template} template" do
      expect(copyright_border_colors(template)).to eq([])
    end
  end

  it "orders TOC2 spacing before indent in the simple template" do
    children = styles(:simple)
      .xpath("//w:style[@w:styleId='TOC2']/w:pPr/*", ns).map(&:name)
    expect(children).to eq(%w[spacing ind])
  end
end
