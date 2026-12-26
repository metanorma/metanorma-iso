# frozen_string_literal: true

require "bundler/setup"
require "metanorma/document"
require "metanorma-iso"
require "metanorma/iso/document"
require "metanorma/iso/html"

# The page title was always the English one, so a French standard lost its
# own title lines from the page.
RSpec.describe Metanorma::Iso::Html::Renderer do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata>
          <title language="en" type="title-main">Cereals</title>
          <title language="fr" type="title-main">Céréales</title>
          <docidentifier>TST 1</docidentifier>
          <language>fr</language>
        </bibdata>
        <sections><clause id="c"><title>Objet</title><p>Texte.</p></clause></sections>
      </metanorma>
    XML
  end

  it "takes the page title in the document's language" do
    html = described_class.new
      .generate_full_document(Metanorma::Iso::Document::Root.from_xml(xml))

    expect(html[%r{<title>.*?</title>}m]).to include("Céréales")
    expect(html[%r{<p class="doc-title">.*?</p>}m]).to include("Céréales")
  end

  # Relaton::Bib::Title#content is a flat string: the inline <stem> of a
  # title with math arrives as raw markup inside it, with no model to
  # render the equation from. Rendering math in titles needs a mixed-content
  # title model (a Relaton Title change), not string parsing here.
  it "keeps math written in a title" do
    skip "Relaton::Bib::Title carries no mixed content: inline math in a title has no model yet"

    math = '<math xmlns="http://www.w3.org/1998/Math/MathML"><mi>NOX</mi></math>'
    titled = xml.sub("Céréales</title>",
                     %(Gaz <stem type="MathML">#{math}</stem></title>))
    html = described_class.new
      .generate_full_document(Metanorma::Iso::Document::Root.from_xml(titled))

    expect(html[%r{<p class="doc-title">.*?</p>}m]).to include("<mi>NOX</mi>")
  end
end
