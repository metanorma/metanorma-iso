# frozen_string_literal: true

require_relative "spec_helper"

# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Iso::Docx::Renderers::ReferencesRenderer do
  let(:adapter) { build_adapter }
  let(:context) { Metanorma::Iso::Docx::Context.new }
  let(:doc) { Uniword::Builder::DocumentBuilder.new }
  let(:inline) do
    Metanorma::Iso::Docx::InlineRenderer.new(context, adapter.resolver, doc)
  end
  let(:renderer) do
    described_class.new(resolver: adapter.resolver, context: context,
                        inline_renderer: inline, walker: adapter)
  end

  def heading_texts(model_class, xml)
    section = parse_model_with_ordering(model_class, xml)
    renderer.render(section, doc)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "references.docx")
      doc.save(path)
      extract_docx(path) do |document, ns|
        return document.xpath("//w:body/w:p", ns).map do |paragraph|
          paragraph.xpath(".//w:t", ns).map(&:text).join
        end
      end
    end
  end

  it "renders a generic reference title collection" do
    texts = heading_texts(
      Metanorma::Document::Components::Sections::ReferencesSection,
      "<references><title>ReachReferencesSection</title></references>",
    )

    expect(texts).to eq(["ReachReferencesSection"])
  end

  it "renders every generic title in order in the same heading paragraph" do
    texts = heading_texts(
      Metanorma::Document::Components::Sections::ReferencesSection,
      "<references><title>First title</title><title>Second title</title></references>",
    )

    expect(texts).to eq(["First titleSecond title"])
  end

  it "prefers the formatted title over the semantic title" do
    texts = heading_texts(
      Metanorma::Standoc::Document::Sections::StandardReferencesSection,
      "<references><title>Semantic title</title><fmt-title>Formatted title</fmt-title></references>",
    )

    expect(texts).to eq(["Formatted title"])
  end

  describe "with a table among the bibitems" do
    def section_xml
      <<~XML
        <references normative="false">
          <fmt-title>Bibliography</fmt-title>
          <bibitem id="b1" anchor="b1" type="standard">
            <biblio-tag>[1]<tab/>FirstRef, </biblio-tag>
            <formattedref>First entry</formattedref>
          </bibitem>
          <table id="t1">
            <tbody>
              <tr><td>CellAlpha</td><td>CellBeta</td></tr>
            </tbody>
          </table>
          <bibitem id="b2" anchor="b2" type="standard">
            <biblio-tag>[2]<tab/>SecondRef, </biblio-tag>
            <formattedref>Second entry</formattedref>
          </bibitem>
        </references>
      XML
    end

    # Bibitems and tables go through the adapter's real dispatch, as in a
    # full conversion.
    def wired_renderer
      walker = Metanorma::Iso::Docx::Renderers::Walker.new(
        ->(node, d) { adapter.send(:dispatch, node, d) },
      )
      described_class.new(resolver: adapter.resolver,
                          context: adapter.instance_variable_get(:@context),
                          inline_renderer: adapter.instance_variable_get(:@inline_renderer),
                          walker: walker)
    end

    # Body blocks in output order: a table as its cell text, a paragraph as
    # the bibitem marker it carries (other paragraphs dropped).
    def body_sequence
      section = parse_model_with_ordering(
        Metanorma::Standoc::Document::Sections::StandardReferencesSection, section_xml
      )
      adapter.send(:reset_state, doc)
      wired_renderer.render(section, doc)
      docx_body_blocks.filter_map do |name, text|
        name == "tbl" ? text : text[/FirstRef|SecondRef/]
      end
    end

    def docx_body_blocks
      Dir.mktmpdir do |dir|
        path = File.join(dir, "references.docx")
        doc.save(path)
        extract_docx(path) do |document, ns|
          document.xpath("//w:body/w:p | //w:body/w:tbl", ns).map do |node|
            [node.name, node.xpath(".//w:t", ns).map(&:text).join]
          end
        end
      end
    end

    it "renders the table cells right after the bibitem that precedes them" do
      expect(body_sequence).to eq(%w[FirstRef CellAlphaCellBeta SecondRef])
    end
  end
end
