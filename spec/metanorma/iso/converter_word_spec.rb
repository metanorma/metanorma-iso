# frozen_string_literal: true

require "spec_helper"
require "metanorma"
require "tmpdir"
require "zip"

RSpec.describe Metanorma::Iso::Converter do
  def member_xml(name, number, type: "semantic")
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" flavor="iso" type="#{type}">
        <bibdata type="standard">
          <title type="main" language="en">Standard #{name}</title>
          <title type="title-main" language="en">Standard #{name}</title>
          <docidentifier type="ISO" primary="true">ISO #{number}</docidentifier>
          <docnumber>#{number}</docnumber>
          <language>en</language><script>Latn</script>
          <status><stage>40</stage><substage>00</substage></status>
          <copyright><from>2025</from><owner><organization><name>ISO</name></organization></owner></copyright>
          <ext><doctype>international-standard</doctype></ext>
        </bibdata>
        <sections>
          <clause id="scope_#{name}" type="scope" inline-header="false" obligation="normative">
            <title>Scope</title><p id="p_#{name}">Member #{name} text.</p>
          </clause>
        </sections>
      </metanorma>
    XML
  end

  def collection_in(dir)
    File.write("#{dir}/one.xml", member_xml("one", 1001))
    File.write("#{dir}/two.xml", member_xml("two", 1002))
    File.write("#{dir}/collection.yml", <<~YAML)
      directives:
        - documents-inline
        - flavor: iso
      bibdata:
        title:
          type: title-main
          language: en
          content: Test collection
        type: collection
        docid:
          type: ISO
          id: ISO 12345
        language: [en]
      manifest:
        level: collection
        title: Test collection
        docref:
          - fileref: one.xml
            identifier: ISO 1001
            format: [xml, presentation, doc]
          - fileref: two.xml
            identifier: ISO 1002
            format: [xml, presentation, doc]
    YAML
    Metanorma::Collection.parse("#{dir}/collection.yml")
  end

  def expect_collection_output(dir)
    expect(File).not_to exist("#{dir}/collection.doc")
    Zip::File.open("#{dir}/collection.docx") do |zip|
      body = Nokogiri::XML(zip.read("word/document.xml")).xpath("//w:t").map(&:text)
      expect(body.grep(/Member/)).to eq(["Member one text.", "Member two text."])
      expect(body).to include("Test collection", "Standard one", "Standard two")
      expect(body).not_to include("PLACEHOLDER")
      expect(zip.read("word/header3.xml")).to include("ISO 12345")
      expect(Nokogiri::XML(zip.read("word/footer3.xml")).text).to include("PAGE", "© ISO")
    end
  end

  def expect_member_outputs(dir)
    %w[one two].each do |name|
      Zip::File.open("#{dir}/#{name}.docx") do |zip|
        expect(zip.read("word/document.xml")).to include("Member #{name} text.")
      end
    end
  end

  def expect_rendered_collection(dir)
    expect_member_outputs(dir)
    # Core removed the combined Word renderer (warn_no_collection_word);
    # older cores still call it.
    if Metanorma::Collection::Renderer.method_defined?(:warn_no_collection_word) ||
       defined?(Metanorma::Collection::Renderer::COLLECTION_DOC_UNAVAILABLE)
      expect(File).to exist("#{dir}/collection.presentation.xml")
      expect(Dir["#{dir}/collection.doc*"]).to be_empty
    else
      expect_collection_output(dir)
    end
  end

  def collection_fragments(word, dir)
    %w[one two].map.with_index do |name, index|
      xml = member_xml(name, 1001 + index, type: "presentation")
      word.convert_init(xml, name, false)
      html = word.postprocess_cleanup(word.convert1(Nokogiri::XML(xml), name, dir))
      Nokogiri::XML(html).at_xpath("/html/body").children.to_xml
    end.join
  end

  let(:wrapper) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" flavor="iso" type="presentation">
        <bibdata type="collection">
          <title type="title-main" language="en">Test collection</title>
          <docidentifier type="ISO" primary="true">ISO 12345</docidentifier>
          <language>en</language>
        </bibdata>
        <sections><clause id="placeholder"><p>PLACEHOLDER</p></clause></sections>
      </metanorma>
    XML
  end

  let(:iso_word) do
    node = Asciidoctor.load("", backend: :iso)
    node.converter.doc_converter(node)
  end

  it "renders :doc members and combines them when core supports collection Word output", :aggregate_failures do
    Dir.mktmpdir do |dir|
      collection_in(dir).render(format: [:doc], output_folder: "#{dir}/out",
                                compile: { install_fonts: false })
      expect_rendered_collection("#{dir}/out")
    end
  end

  it "combines both members with the ISO collection header through doc_converter", :aggregate_failures do
    Dir.mktmpdir do |dir|
      iso_word.options[:collection_doc] = collection_fragments(iso_word, dir)
      iso_word.convert("#{dir}/collection.presentation.xml", wrapper, false)
      expect_collection_output(dir)
    end
  end

  context "with a derived flavor that overrides doc_converter" do
    let(:flavor) do
      Class.new(described_class) do
        def doc_converter(node)
          node.fetch(:word)
        end
      end
    end

    let(:word) { instance_spy(Metanorma::Iso::Docx::Converter) }
    let(:converter) { flavor.new("iso", {}) }

    before do
      presentation = instance_spy(IsoDoc::Iso::PresentationXMLConvert)
      html = instance_spy(IsoDoc::Convert)
      allow(converter).to receive_messages(presentation_xml_converter: presentation,
                                           html_converter: html, pdf_converter: nil)
    end

    it "calls the override with the original Word output path" do
      Dir.mktmpdir do |dir|
        converter.instance_variable_set(:@filename, "#{dir}/test")
        converter.outputs({ word: word }, "<metanorma/>")
        expect(word).to have_received(:convert).with("#{dir}/test.presentation.xml", nil, false, "#{dir}/test.doc")
      end
    end
  end
end
