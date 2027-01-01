# frozen_string_literal: true

require_relative "../spec_helper"

RSpec.describe Metanorma::Iso::Docx::Renderers::ImageRenderer do
  let(:adapter) { build_adapter }
  let(:real_image_path) { "spec/assets/rice_image1.png" }

  it "uses FigureGraphic for images inside a figure (matches reference DOCX)" do
    xml = minimal_iso_xml(<<~INNER)
      <sections>
        <clause id="c1">
          <title>Scope</title>
          <figure id="f1">
            <image src="#{real_image_path}" mimetype="image/png"/>
          </figure>
        </clause>
      </sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      styles = pkg.document.body.paragraphs.map { |p| para_style_value(p) }
      expect(styles).to include("FigureGraphic"),
        "figure-wrapped image should use FigureGraphic, got: #{styles.inspect}"
    end
  end

  it "renders alt text as fallback when source cannot be resolved" do
    xml = minimal_iso_xml(<<~INNER)
      <sections>
        <clause id="c1">
          <title>Scope</title>
          <figure id="f1">
            <image src="/does/not/exist.png" mimetype="image/png" alt="Missing diagram"/>
          </figure>
        </clause>
      </sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      texts = pkg.document.body.paragraphs.flat_map do |p|
        p.runs.map(&:text).compact
      end
      expect(texts.join).to include("Missing diagram"),
        "fallback should include alt text, got: #{texts.inspect}"
    end
  end

  it "is callable directly via #call (used by FigureRenderer)" do
    renderer = described_class.new(
      resolver: adapter.resolver,
      context: adapter.context,
      inline_renderer: nil,
      walker: nil,
    )
    expect(renderer.method(:call)).to be_a(Method)
  end

  it "sizes images from their intrinsic pixels and caps them at 6M EMU" do
    xml = minimal_iso_xml(<<~INNER)
      <sections>
        <clause id="c1">
          <title>Scope</title>
          <figure id="f1">
            <image src="spec/assets/rice_image1.png" mimetype="image/png" width="200" height="auto"/>
          </figure>
          <figure id="f2">
            <image src="spec/assets/rice_image1.png" mimetype="image/png" width="auto" height="auto"/>
          </figure>
        </clause>
      </sections>
    INNER
    extents = docx_image_extents(xml)
    expect(extents.size).to eq 2
    expect(extents[0]).to eq [200 * 9525, 1_603_341]
    intrinsic_w = 922 * 9525
    intrinsic_h = 776 * 9525
    expect(extents[1]).to eq [6_000_000,
                              (intrinsic_h * (6_000_000.0 / intrinsic_w)).to_i]
  end

  it "reads explicit pt/in dimensions and scales a height-only image" do
    xml = minimal_iso_xml(<<~INNER)
      <sections>
        <clause id="c1">
          <title>Scope</title>
          <figure id="f1">
            <image src="spec/assets/rice_image1.png" mimetype="image/png" width="72pt" height="1in"/>
          </figure>
          <figure id="f2">
            <image src="spec/assets/rice_image1.png" mimetype="image/png" width="auto" height="100"/>
          </figure>
        </clause>
      </sections>
    INNER
    expect(docx_image_extents(xml))
      .to eq [[72 * 12_700, 914_400], [1_131_707, 100 * 9525]]
  end

  def docx_image_extents(xml)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "output.docx")
      build_adapter.convert(xml, path)
      extents = nil
      Zip::File.open(path) do |zip|
        doc = moxml_tree(zip.read("word/document.xml")).remove_namespaces!
        extents = doc.xpath("//inline/extent").map do |extent|
          [extent["cx"].to_i, extent["cy"].to_i]
        end
      end
      extents
    end
  end
end
