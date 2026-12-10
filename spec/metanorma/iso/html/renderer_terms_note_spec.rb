# frozen_string_literal: true

require "bundler/setup"
require "metanorma/document"
require "metanorma-iso"
require "metanorma/iso/document"
require "metanorma/iso/html"

# A note placed directly in a terms section, before its entries, was not
# read by the terms section model, so its text never reached the HTML.
RSpec.describe Metanorma::Iso::Html::Renderer do
  def html
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata><title language="en" type="main">Invented title</title></bibdata>
        <sections>
          <terms id="terms"><fmt-title depth="1">3 Terms</fmt-title>
            <note id="terms-note"><fmt-name><span class="fmt-caption-label">NOTE</span></fmt-name>
              <p id="terms-note-p">These terms come from an invented glossary.</p></note>
            <term id="t1"><fmt-preferred><p>widget</p></fmt-preferred></term>
          </terms>
        </sections>
      </metanorma>
    XML
    root = Metanorma::Iso::Document::Root.from_xml(xml)
    described_class.new.generate_full_document(root)
  end

  it "keeps a note placed directly in the terms section" do
    expect(html).to include("These terms come from an invented glossary.")
  end
end
