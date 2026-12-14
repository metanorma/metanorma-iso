# frozen_string_literal: true

require_relative "spec_helper"

# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe IsoDoc::Iso::Docx::Renderers::ReferencesRenderer do
  let(:adapter) { build_adapter }
  let(:context) { IsoDoc::Iso::Docx::Context.new }
  let(:doc) { Uniword::Builder::DocumentBuilder.new }
  let(:inline) do
    IsoDoc::Iso::Docx::InlineRenderer.new(context, adapter.resolver, doc)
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
end
