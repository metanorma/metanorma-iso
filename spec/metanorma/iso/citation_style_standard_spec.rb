# frozen_string_literal: true

require_relative "../../spec_helper"

RSpec.describe Metanorma::Iso::CitationStyle do
  # A standard keeps the style's report entries and their home split: a
  # home standard renders as its title alone, its designation carried by
  # the biblio-tag ahead of the formattedref
  def home_standard
    Relaton::Iso::Item.from_xml(<<~XML)
      <bibitem type="standard">
        <title>Quality management systems - Requirements</title>
        <docidentifier type="ISO" primary="true">ISO 9001:2015</docidentifier>
        <date type="published"><on>2015</on></date>
      </bibitem>
    XML
  end

  it "renders a home standard as its title alone" do
    renderer = Relaton::Render::Iso690::Renderer.new(style: described_class::STYLE_PATH)
    expect(renderer.render(home_standard)).to eq(
      "<em><span class='stddocTitle'>Quality management systems - Requirements</span></em>",
    )
  end

  # A reference whose own language differs from the document's (OIML
  # records carry ISO 639-2 codes like "eng"): the per-language renderer
  # General#renderer_for builds must carry this style, not the engine's
  # default author-date style
  it "renders a reference in another language with the ISO style" do
    bib = <<~XML
      <references>
        <bibitem id="oiml-v1" type="standard">
          <title>International vocabulary of terms in legal metrology (VIML)</title>
          <docidentifier type="OIML" primary="true">OIML V 1</docidentifier>
          <language>eng</language>
          <relation type="instanceOf">
            <bibitem type="standard">
              <title>International vocabulary of terms in legal metrology (VIML)</title>
              <docidentifier type="OIML" primary="true">OIML V 1:2022</docidentifier>
            </bibitem>
          </relation>
        </bibitem>
      </references>
    XML
    renderer = described_class.new("language" => "en", "script" => "Latn")
    out = renderer.render_all(bib)
    expect(out["oiml-v1"][:formattedref]).to eq(
      "<em><span class='stddocTitle'>International vocabulary of terms in legal metrology (VIML)</span></em>.",
    )
  end
end
