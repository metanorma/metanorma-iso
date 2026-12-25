# frozen_string_literal: true

require_relative "spec_helper"
require "metanorma/iso/docx/pre_parse_pruner"
require "tmpdir"

RSpec.describe Metanorma::Iso::Docx::PreParsePruner do # rubocop:disable RSpec/SpecFilePathFormat
  let(:rice) { File.expand_path("../../../examples/rice.presentation.xml", __dir__) }

  let(:document) do
    Nokogiri::XML(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" xmlns:x="urn:example">
        <metanorma-extension/><localized-strings/><fmt-footnote-container/><termdocsource/>
        <x:localized-strings/>
        <formula><fmt-footnote-container/></formula>
      </metanorma>
    XML
  end

  it "retains formula and foreign elements while removing root metadata", :aggregate_failures do
    described_class.prune(document)

    expect(document.root.element_children.map { |node| [node.namespace.prefix, node.name] })
      .to eq([%w[x localized-strings], [nil, "formula"]])
    expect(document.xpath("//*[local-name()='fmt-footnote-container']").map { |node| node.parent.name })
      .to eq(["formula"])
  end

  describe "amends with a presentation form" do
    let(:amends) do
      Nokogiri::XML(<<~XML)
        <iso-standard xmlns="https://www.metanorma.org/ns/iso"><sections>
          <clause id="c1"><amend id="a1"/><semx element="amend" source="a1"/></clause>
          <clause id="c2"><amend id="a2"/></clause>
          <clause id="c3"><amend id="a3"/><semx element="tt" source="a3"/></clause>
        </sections></iso-standard>
      XML
    end

    before { described_class.prune(amends) }

    it "drops only the semantic amend whose semx element=amend sits beside it" do
      expect(amends.xpath("//*[local-name()='amend']").map { |n| n["id"] }).to eq(%w[a2 a3])
    end

    it "keeps every semx" do
      expect(amends.xpath("//*[local-name()='semx']").size).to eq(2)
    end
  end

  describe "amends whose semx parent the model may not read" do
    let(:amends) do
      Nokogiri::XML(<<~XML)
        <iso-standard xmlns="https://www.metanorma.org/ns/iso">
          <sections><clause id="c1"><amend id="a0"><newcontent>
            <clause id="nc"><amend id="a1"/><semx element="amend" source="a1"/></clause>
          </newcontent></amend></clause></sections>
          <annex id="an"><amend id="a2"/><semx element="amend" source="a2"/>
            <clause id="ac"><clause id="acc"><amend id="a3"/><semx element="amend" source="a3"/></clause></clause>
            <appendix id="ap"><amend id="a4"/><semx element="amend" source="a4"/></appendix>
          </annex>
          <bibliography><references id="r"><amend id="a5"/><semx element="amend" source="a5"/></references></bibliography>
        </iso-standard>
      XML
    end

    before { described_class.prune(amends) }

    it "prunes only inside clauses parsed as IsoClauseSection" do
      expect(amends.xpath("//*[local-name()='amend']").map { |n| n["id"] }).to eq(%w[a0 a1 a2 a5])
    end
  end

  describe "amends in the preface's clause-like sections" do
    let(:amends) do
      Nokogiri::XML(<<~XML)
        <iso-standard xmlns="https://www.metanorma.org/ns/iso"><preface>
          <abstract id="ab"><amend id="a1"/><semx element="amend" source="a1"/></abstract>
          <foreword id="fw"><amend id="a2"/><semx element="amend" source="a2"/></foreword>
          <introduction id="i0"><amend id="a3"/><semx element="amend" source="a3"/>
            <clause id="ic"><amend id="a4"/><semx element="amend" source="a4"/>
              <clause id="icc"><amend id="a5"/><semx element="amend" source="a5"/></clause>
            </clause>
          </introduction>
        </preface>
        <sections><clause id="c"><introduction id="ci"><amend id="a6"/><semx element="amend" source="a6"/></introduction></clause></sections>
        </iso-standard>
      XML
    end

    before { described_class.prune(amends) }

    it "prunes in abstract, introduction and its subclauses, which parse as IsoClauseSection" do
      expect(amends.xpath("//*[local-name()='amend']").map { |n| n["id"] }).to eq(%w[a2 a6])
    end
  end

  describe "amends in bibliography and colophon clauses" do
    let(:amends) do
      Nokogiri::XML(<<~XML)
        <iso-standard xmlns="https://www.metanorma.org/ns/iso">
          <bibliography>
            <clause id="bc"><amend id="a1"/><semx element="amend" source="a1"/>
              <clause id="bcc"><amend id="a2"/><semx element="amend" source="a2"/></clause>
            </clause>
            <references id="r"><amend id="a3"/><semx element="amend" source="a3"/></references>
          </bibliography>
          <colophon><clause id="cc"><amend id="a4"/><semx element="amend" source="a4"/></clause></colophon>
        </iso-standard>
      XML
    end

    before { described_class.prune(amends) }

    it "prunes in their clauses, which parse as IsoClauseSection, but not in references" do
      expect(amends.xpath("//*[local-name()='amend']").map { |n| n["id"] }).to eq(%w[a3])
    end
  end

  it "reduces the element count on rice" do
    xml = Nokogiri::XML(File.read(rice))
    before = xml.xpath("//*").size
    described_class.prune(xml)

    expect(xml.xpath("//*").size).to be < before
  end

  it "preserves the canonical rice DOCX document XML", :slow do
    pruned = canonical_document
    allow(described_class).to receive(:prune)

    expect(canonical_document).to eq(pruned)
  end

  def canonical_document
    Dir.mktmpdir("pre-parse-pruner-") do |dir|
      output = File.join(dir, "rice.docx")
      Metanorma::Iso::Docx::Adapter.new.convert(rice, output)
      extract_docx(output) { |xml, ns| canonicalize(xml, ns) }
    end
  end

  def canonicalize(xml, namespaces)
    # Uniword generates fresh paragraph/revision IDs and uses a temporary
    # image filename as the drawing name. Keep links and drawing content.
    namespaces = namespaces.merge(
      "w14" => "http://schemas.microsoft.com/office/word/2010/wordml",
      "wp" => "http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing",
    )
    xml.xpath("//w:p/@w14:paraId | //w:p/@w:rsidR", namespaces).remove
    xml.xpath("//wp:docPr", namespaces).each do |drawing|
      next unless drawing["name"]&.match?(/\Aimg\d{8}-\d+-[a-z0-9]+\z/)

      drawing["name"] = "embedded image"
      drawing.remove_attribute("id")
    end
    xml.canonicalize
  end
end
