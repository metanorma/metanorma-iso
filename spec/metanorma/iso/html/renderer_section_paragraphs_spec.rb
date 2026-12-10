# frozen_string_literal: true

require "bundler/setup"
require "metanorma/document"
require "metanorma-iso"
require "metanorma/iso/document"
require "metanorma/iso/html"

# Paragraphs placed directly under <sections> besides the title paragraph
# (a "SECTION 1" supertitle line, a cover line carrying a standard number)
# are document content and must reach the HTML.
RSpec.describe Metanorma::Iso::Html::Renderer do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata>
          <title language="en" type="main">Invented sample title</title>
          <docidentifier>TST 1</docidentifier>
          <language>en</language>
        </bibdata>
        <sections>
          <p class="zzSTDTitle1" id="t">Invented sample title</p>
          <p id="s">SECTION 7 supertitle line</p>
          <p id="n">TST X 0001 cover line</p>
          <clause id="c"><title>Scope</title><p>Body text.</p></clause>
        </sections>
      </metanorma>
    XML
  end
  let(:html) do
    root = Metanorma::Iso::Document::Root.from_xml(xml)
    described_class.new.generate_full_document(root)
  end

  it "keeps the supertitle paragraph under sections" do
    expect(html).to include("SECTION 7 supertitle line")
  end

  it "keeps the cover line paragraph under sections" do
    expect(html).to include("TST X 0001 cover line")
  end

  it "drops only the title paragraph when the title is rendered" do
    expect(html).not_to include("zzSTDTitle1")
  end
end
