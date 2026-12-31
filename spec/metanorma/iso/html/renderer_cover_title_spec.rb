# frozen_string_literal: true

require "bundler/setup"
require "metanorma/document"
require "metanorma-iso"
require "metanorma/iso/document"
require "metanorma/iso/html"

# The cover looks titles up by language ("en", "fr"). A document whose only
# title is in another language must still show its title on the cover.
RSpec.describe Metanorma::Iso::Html::Renderer do
  def cover_html(title_xml)
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation">
        <bibdata>#{title_xml}<docidentifier>TST 1</docidentifier><language>ja</language></bibdata>
        <sections/>
      </metanorma>
    XML
    root = Metanorma::Iso::Document::Root.from_xml(xml)
    renderer = described_class.new
    renderer.generate_full_document(root)
    renderer.render_coverpage(root)
  end

  it "shows a title that is in neither English nor French" do
    expect(cover_html(%(<title language="ja" type="main">Invented Japanese title</title>)))
      .to include("Invented Japanese title")
  end

  it "keeps the English title as it is" do
    expect(cover_html(%(<title language="en" type="main">Invented English title</title>)))
      .to include("Invented English title")
  end

  it "renders the French title box only for a French title", :aggregate_failures do
    english = %(<title language="en" type="main">Invented English title</title>)
    french = %(<title language="fr" type="main">Titre inventé</title>)

    expect(cover_html(english)).not_to include("cover-title-fr")
    expect(cover_html(english + french))
      .to include('<div class="cover-title-fr"><span>Titre inventé</span></div>')
  end
end
