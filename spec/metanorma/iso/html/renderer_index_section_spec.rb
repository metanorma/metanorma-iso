# frozen_string_literal: true

require "bundler/setup"
require "metanorma/document"
require "metanorma-iso"
require "metanorma/iso/document"
require "metanorma/iso/html"

RSpec.describe Metanorma::Iso::Html::Renderer do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/iso">
        <sections><clause id="c1" displayorder="1"><title>Scope</title><p id="p1">Body.</p></clause></sections>
        <indexsect id="idx" displayorder="2">
          <title>Index of terms</title>
          <ul><li><p>alpha, 1.1</p></li></ul>
        </indexsect>
      </metanorma>
    XML
  end
  let(:document) { Metanorma::Iso::Document::Root.from_xml(xml) }
  let(:renderer) { described_class.new }

  # The index entries parse once metanorma-standoc maps indexsect as a
  # Content-Section; this checks the ISO renderer places the section at all.
  it "renders the index section after the body" do
    allow(renderer).to receive(:render).and_call_original
    allow(renderer).to receive(:render).with(document.indexsect)
      .and_return("<div>INDEX-SECTION</div>")
    html = renderer.generate_full_document(document)
    expect(html.index("INDEX-SECTION")).to be > html.index("Body.")
  end
end
