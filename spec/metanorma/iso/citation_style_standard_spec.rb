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
end
