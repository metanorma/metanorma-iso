# frozen_string_literal: true

require_relative "spec_helper"
require "tmpdir"

RSpec.describe Metanorma::Iso::Docx::SourcecodeRenderer do
  let(:adapter) { build_adapter }
  let(:resolver) { adapter.resolver }
  let(:context) { Metanorma::Iso::Docx::Context.new }
  let(:doc) { adapter.send(:create_document) }
  let(:inline) { Metanorma::Iso::Docx::InlineRenderer.new(context, resolver, doc) }
  let(:renderer) { described_class.new(resolver, inline) }

  describe "#render with fmt_sourcecode" do
    it "renders code text as a single paragraph" do
      sourcecode = sourcecode_with_fmt(<<~XML.chomp)
        <fmt-sourcecode lang="ruby"><span class="nb">puts</span> "hi"</fmt-sourcecode>
      XML

      renderer.render(sourcecode, doc)
      para = doc.model.body.paragraphs.first

      expect(para_style_value(para)).to eq("Code")
      expect(collect_text(para)).to include('puts "hi"')
    end

    it "renders callouts as superscript runs with parens" do
      sourcecode = sourcecode_with_fmt(<<~XML.chomp)
        <fmt-sourcecode><span class="c"><callout target="_callout-1">1</callout></span></fmt-sourcecode>
      XML

      renderer.render(sourcecode, doc)
      para = doc.model.body.paragraphs.first

      callout_run = para.runs.find { |r| r.properties&.vertical_align }
      expect(callout_run).not_to be_nil
      expect(callout_run.properties.vertical_align.value).to eq("superscript")
      expect(run_text(callout_run)).to eq("(1)")
    end

    it "preserves line breaks within code text" do
      sourcecode = sourcecode_with_fmt(<<~XML.chomp)
        <fmt-sourcecode>line one
line two</fmt-sourcecode>
      XML

      renderer.render(sourcecode, doc)
      para = doc.model.body.paragraphs.first

      breaks = para.runs.select { |r| r.break }
      expect(breaks.size).to eq(1)
    end

    it "skips block elements (dl) inside fmt-sourcecode" do
      sourcecode = sourcecode_with_fmt(<<~XML.chomp)
        <fmt-sourcecode>code<dl><dt>1</dt><dd>note</dd></dl></fmt-sourcecode>
      XML

      renderer.render(sourcecode, doc)
      para = doc.model.body.paragraphs.first

      expect(collect_text(para)).to eq("code")
    end
  end

  describe "#render with callout annotations" do
    it "emits annotation paragraphs after the code paragraph" do
      xml = <<~XML.chomp
        <sourcecode id="_s1" lang="ruby">
          <body>puts "hi"</body>
          <callout-annotation anchor="_callout-1" id="_ca1">
            <p>This is a note.</p>
          </callout-annotation>
          <fmt-sourcecode lang="ruby">puts "hi"</fmt-sourcecode>
        </sourcecode>
      XML

      sourcecode = parse_model_with_ordering(
        Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock, xml
      )
      renderer.render(sourcecode, doc)

      paragraphs = doc.model.body.paragraphs.to_a
      expect(paragraphs.size).to eq(2)
      expect(collect_text(paragraphs.first)).to include('puts "hi"')
      expect(collect_text(paragraphs.last)).to include("This is a note.")
    end
  end

  describe "#render falls back to body when no fmt_sourcecode" do
    it "renders body content as plain text" do
      xml = '<sourcecode id="_s1" lang="ruby"><body>plain code line</body></sourcecode>'
      sourcecode = parse_model_with_ordering(
        Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock, xml
      )

      renderer.render(sourcecode, doc)
      para = doc.model.body.paragraphs.first

      expect(collect_text(para)).to include("plain code line")
    end
  end

  def sourcecode_with_fmt(fmt_inner_xml)
    xml = "<sourcecode id=\"_s1\" lang=\"ruby\">#{fmt_inner_xml}</sourcecode>"
    parse_model_with_ordering(
      Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock, xml
    )
  end

  def collect_text(para)
    para.runs.map { |r| run_text(r) }.join
  end
end

# Kept apart from the renderer group above so it does not inherit its lets.
RSpec.describe Metanorma::Iso::Docx::SourcecodeRenderer, "#render" do
  def caption_text
    "zqcaption title"
  end

  def code_text
    "zqcode line"
  end

  # Presentation-XML shape: <name> plus the rendered <fmt-name> with its
  # caption-label span, then <body> and <fmt-sourcecode>.
  def sourcecode_with_caption
    <<~XML
      <sourcecode id="_s1" lang="ruby">
        <name>#{caption_text}</name>
        <fmt-name><span class="fmt-caption-label">Listing <semx element="autonum" source="_s1">1</semx></span><span class="fmt-caption-delim"> — </span><semx element="name" source="_s1">#{caption_text}</semx></fmt-name>
        <body>#{code_text}</body>
        <fmt-sourcecode lang="ruby">#{code_text}</fmt-sourcecode>
      </sourcecode>
    XML
  end

  def sourcecode_name_only
    <<~XML
      <sourcecode id="_s1" lang="ruby">
        <name>#{caption_text}</name>
        <fmt-sourcecode lang="ruby">#{code_text}</fmt-sourcecode>
      </sourcecode>
    XML
  end

  def sourcecode_uncaptioned
    <<~XML
      <sourcecode id="_s1" lang="ruby">
        <fmt-sourcecode lang="ruby">#{code_text}</fmt-sourcecode>
      </sourcecode>
    XML
  end

  def document_xml(inner)
    xml = minimal_iso_xml(
      "<sections><clause id=\"c1\"><title>Scope</title>#{inner}</clause></sections>",
    )
    convert_and_extract(build_adapter, xml) do |pkg|
      return pkg.document.to_xml
    end
  end

  def wrappers
    {
      "a clause" => ->(s) { s },
      "an example" => ->(s) { "<example id=\"e1\">#{s}</example>" },
      "a figure" => ->(s) { "<figure id=\"f1\">#{s}</figure>" },
      "a list item" => ->(s) { "<ul id=\"u1\"><li><p>x</p>#{s}</li></ul>" },
      "a table cell" => lambda { |s|
        "<table id=\"t1\"><tbody><tr><td>#{s}</td></tr></tbody></table>"
      },
    }
  end

  describe "a footnote in the code" do
    let(:ns) { { "w" => "http://schemas.openxmlformats.org/wordprocessingml/2006/main" } }

    # The shape isodoc's presentation step writes: the <fn> stays inline in
    # <body> and is copied as a direct child of <fmt-sourcecode>, which
    # the model does not map.
    def sourcecode_with_footnote
      fn_label = '<fmt-fn-label><span class="fmt-caption-label"><sup>' \
                 '<semx element="autonum" source="_fn1">1</semx>' \
                 '<span class="fmt-label-delim">)</span></sup></span></fmt-fn-label>'
      <<~XML
        <sourcecode id="_s1" lang="ruby">
          <body>#{code_text}<fn reference="1" id="_fnb" target="_fnt"><p id="_pb">zqfootnote text</p>#{fn_label}</fn>
        puts "bye"</body>
          <fmt-sourcecode lang="ruby">#{code_text}<fn reference="1" id="_fn1" target="_fnt"><p id="_p1">zqfootnote text</p>#{fn_label}</fn>
        puts "bye"</fmt-sourcecode>
        </sourcecode>
      XML
    end

    def docx_parts(inner)
      xml = minimal_iso_xml(
        "<sections><clause id=\"c1\"><title>Scope</title>#{inner}</clause></sections>",
      )
      Dir.mktmpdir do |dir|
        path = File.join(dir, "o.docx")
        build_adapter.convert(xml, path)
        Zip::File.open(path) do |zip|
          return %w[word/document.xml word/footnotes.xml]
              .map { |name| Nokogiri::XML(zip.read(name)) }
        end
      end
    end

    def code_paragraph(document)
      document.xpath("//w:p[w:pPr/w:pStyle/@w:val='Code']", ns)
        .find { |p| p.text.include?(code_text) }
    end

    def footnote_text(footnotes, ref)
      footnotes.at_xpath("//w:footnote[@w:id='#{ref&.[]('w:id')}']", ns)&.text
    end

    it "puts the reference in the code paragraph and the text in footnotes.xml",
       :aggregate_failures do
      document, footnotes = docx_parts(sourcecode_with_footnote)
      ref = code_paragraph(document)&.at_xpath(".//w:footnoteReference", ns)

      expect(ref).not_to be_nil
      # The ")" run is the ISO reference label; w:br adds no text.
      expect(code_paragraph(document)&.text).to eq("#{code_text})puts \"bye\"")
      expect(footnote_text(footnotes, ref)).to include("zqfootnote text")
    end
  end

  %w[a\ clause an\ example a\ figure a\ list\ item a\ table\ cell].each do |label|
    it "prints the fmt-name caption and the code once each in #{label}",
       :aggregate_failures do
      xml = document_xml(wrappers.fetch(label).call(sourcecode_with_caption))

      expect(xml.scan(caption_text).size).to eq(1)
      expect(xml.scan(code_text).size).to eq(1)
    end

    it "prints a name-only caption once in #{label}", :aggregate_failures do
      xml = document_xml(wrappers.fetch(label).call(sourcecode_name_only))

      expect(xml.scan(caption_text).size).to eq(1)
      expect(xml.scan(code_text).size).to eq(1)
    end

    it "adds no caption to uncaptioned sourcecode in #{label}",
       :aggregate_failures do
      xml = document_xml(wrappers.fetch(label).call(sourcecode_uncaptioned))

      expect(xml.scan(caption_text).size).to eq(0)
      expect(xml.scan(code_text).size).to eq(1)
    end
  end
end
