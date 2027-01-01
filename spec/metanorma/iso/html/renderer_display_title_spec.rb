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

  it "keeps math written in a title" do
    math = '<math xmlns="http://www.w3.org/1998/Math/MathML"><mi>NOX</mi></math>'
    titled = xml.sub("Céréales</title>",
                     %(Gaz <stem type="MathML">#{math}</stem></title>))
    html = described_class.new
      .generate_full_document(Metanorma::Iso::Document::Root.from_xml(titled))

    expect(html[%r{<p class="doc-title">.*?</p>}m]).to include("<mi>NOX</mi>")
  end

  it "reads a formula once in the page title" do
    math = '<math xmlns="http://www.w3.org/1998/Math/MathML">' \
           "<msub><mi>x</mi><mn>1</mn></msub></math>"
    stem = %(<stem type="MathML">#{math}<asciimath>x_1</asciimath></stem>)
    titled = xml.sub("Céréales</title>", "Nombre #{stem} et plus</title>")
    html = described_class.new
      .generate_full_document(Metanorma::Iso::Document::Root.from_xml(titled))

    expect(html[%r{<title>(.*?)</title>}m, 1].strip)
      .to eq "Nombre x_1 et plus"
  end

  it "falls back to a title in another language" do
    english = xml.sub(%r{<title language="fr".*?</title>}, "")
    html = described_class.new
      .generate_full_document(Metanorma::Iso::Document::Root.from_xml(english))

    expect(html[%r{<title>(.*?)</title>}m, 1].strip).to eq "Cereals"
  end

  it "reads the title of a flavour with the plain title model" do
    bibdata = Metanorma::Document::Components::BibData::BibData.from_xml(
      '<bibdata><title language="en">My title</title></bibdata>',
    )

    expect(described_class.new.extract_display_title(bibdata)).to eq "My title"
  end
end
