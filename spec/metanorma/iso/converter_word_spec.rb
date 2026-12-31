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

  def expect_member_outputs(dir)
    %w[one two].each do |name|
      Zip::File.open("#{dir}/#{name}.docx") do |zip|
        expect(zip.read("word/document.xml")).to include("Member #{name} text.")
      end
    end
  end

  # A collection has no combined Word output: the members render on their
  # own (core warns and skips the combined document).
  def expect_rendered_collection(dir)
    expect_member_outputs(dir)
    expect(File).to exist("#{dir}/collection.presentation.xml")
    expect(Dir["#{dir}/collection.doc*"]).to be_empty
  end

  it "renders :doc members and produces no combined collection Word file", :aggregate_failures do
    Dir.mktmpdir do |dir|
      collection_in(dir).render(format: [:doc], output_folder: "#{dir}/out",
                                compile: { install_fonts: false })
      expect_rendered_collection("#{dir}/out")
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
      presentation = instance_spy(Metanorma::Iso::Presentation::XMLConvert)
      html = instance_spy(Metanorma::Presentation::Convert)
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
