# frozen_string_literal: true

require "bundler/setup"
require "metanorma/document"
require "metanorma-iso"
require "metanorma/iso/document"
require "metanorma/iso/html"

# A terms section may carry any basic block besides its entries; each one is
# document content and must be parsed and reach the HTML.
RSpec.describe Metanorma::Iso::Document::Sections::IsoTermsSection do
  def parse(block)
    Metanorma::Iso::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata><title language="en" type="main">Invented</title><language>en</language></bibdata>
        <sections><terms id="t"><title>Terms and definitions</title>#{block}</terms></sections>
      </metanorma>
    XML
  end

  def render(block)
    Metanorma::Iso::Html::Renderer.new.generate_full_document(parse(block))
  end

  {
    "p" => '<p id="b">zqmark</p>',
    "ul" => '<ul id="b"><li><p>zqmark</p></li></ul>',
    "ol" => '<ol id="b"><li><p>zqmark</p></li></ol>',
    "table" => '<table id="b"><tbody><tr><td>zqmark</td></tr></tbody></table>',
    "figure" => '<figure id="b"><pre id="bp">zqmark</pre></figure>',
    "formula" => '<formula id="b"><stem type="AsciiMath"><asciimath>zqmark</asciimath></stem></formula>',
    "sourcecode" => '<sourcecode id="b">zqmark</sourcecode>',
    "quote" => '<quote id="b"><p>zqmark</p></quote>',
    "example" => '<example id="b"><p>zqmark</p></example>',
    "note" => '<note id="b"><p>zqmark</p></note>',
    "admonition" => '<admonition id="b" type="caution"><p>zqmark</p></admonition>',
    "dl" => '<dl id="b"><dt>zqmark</dt><dd><p>meaning</p></dd></dl>',
    "key" => '<key id="b"><dl><dt>zqmark</dt><dd><p>meaning</p></dd></dl></key>',
    "requirement" => '<requirement id="b"><description><p>zqmark</p></description></requirement>',
    "recommendation" => '<recommendation id="b"><description><p>zqmark</p></description></recommendation>',
    "permission" => '<permission id="b"><description><p>zqmark</p></description></permission>',
  }.each do |element, block|
    it "renders a #{element}" do
      expect(render(block)).to include("zqmark")
    end
  end

  # The HTML renderer has no <pre> renderer in any section yet, so only the
  # model is checked here.
  it "parses a pre" do
    section = parse('<pre id="b">zqmark</pre>').sections.terms.first
    expect(section.literal_blocks.size).to eq(1)
  end

  # The converter emits one <definitions> per symbols and abbreviations
  # subclause of a terms section
  it "keeps every definitions section" do
    blocks = %w[zqsymbol zqabbrev].map.with_index do |word, i|
      %(<definitions id="d#{i}"><dl><dt>#{word}</dt><dd><p>meaning</p></dd></dl></definitions>)
    end.join

    section = parse(blocks).sections.terms.first
    expect(Array(section.definitions).map(&:id)).to eq(%w[d0 d1])
    expect(render(blocks)).to include("zqsymbol", "zqabbrev")
  end
end
