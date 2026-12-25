# frozen_string_literal: true

require "tmpdir"
require "metanorma/iso/docx"
require File.expand_path("../../support/osd_docx_builder", __dir__)

# The card groups the importer integration specs by feature.
RSpec.describe Metanorma::Iso::Docx::Importer do # rubocop:disable RSpec/SpecFilePathFormat
  subject(:importer) { described_class.new }

  let(:document) { import(cover, properties) }
  let(:bibdata) { document.bibdata }
  let(:properties) do
    {
      "intro" => "Test equipment", "main" => "Terminology",
      "compl" => "Sensors", "full" => "Test equipment — Terminology — Sensors"
    }
  end
  let(:cover) do
    [
      styled("zzCoverlarge", "ISO 99999-2:2025(en)"),
      styled("zzCover", "Second edition"),
      styled("zzCover", "2025-03"),
      styled("zzCover", "Date: 2025-03-10"),
      OsdDocxBuilder.paragraph("CoverTitleA1", OsdDocxBuilder.field(" DOCPROPERTY main ", "Cover series — Cover main —")),
      styled("CoverTitleA2", "Part 2: Cover part"),
    ].join
  end

  def foreword
    OsdDocxBuilder.paragraph("ForewordText", [
      OsdDocxBuilder.text("See "), OsdDocxBuilder.field(" REF _Ref123 ", "stale reference"),
      OsdDocxBuilder.field(" PAGEREF _Ref123 ", "7"),
      OsdDocxBuilder.field(" TOC ", "cached contents"), OsdDocxBuilder.text("the "),
      '<w:hyperlink w:anchor="intro"><w:r><w:t>introduction</w:t></w:r></w:hyperlink>',
      OsdDocxBuilder.text("."),
      '<w:fldSimple w:instr=" REF _Ref124 "><w:r><w:t>stale</w:t></w:r></w:fldSimple>'
    ].join)
  end

  def toc
    <<~XML
      <w:sdt>
        <w:sdtPr><w:docPartObj><w:docPartGallery w:val="Table of Contents"/></w:docPartObj></w:sdtPr>
        <w:sdtContent>#{styled('ForewordText', 'Cached TOC entry')}</w:sdtContent>
      </w:sdt>
    XML
  end

  def styled(style, text)
    OsdDocxBuilder.paragraph(style, OsdDocxBuilder.text(text))
  end

  def import(body, custom = {})
    Dir.mktmpdir do |dir|
      path = File.join(dir, "osd.docx")
      OsdDocxBuilder.write(path, body: body, properties: custom)
      importer.import(path)
    end
  end

  def titles_for(bib, language)
    bib.title(language).to_h { |title| [title.type, title.content] }
  end

  it "returns an ISO document with Relaton bibliography data", :aggregate_failures do
    expect(document).to be_a(Metanorma::Iso::Document::Root)
    expect(bibdata).to be_a(Relaton::Iso::ItemData)
  end

  it "uses the custom properties for the localized title" do
    expect(titles_for(bibdata, "en")).to eq(
      "title-intro" => "Test equipment", "title-main" => "Terminology",
      "title-part" => "Sensors", "main" => "Test equipment — Terminology — Sensors"
    )
  end

  it "uses the cover reference language for custom titles" do
    french_cover = cover.sub("(en)", "(fr)")
    title = import(french_cover, properties).bibdata.title("fr")
      .find { |t| t.type == "title-main" }

    expect(title.language).to eq("fr")
  end

  it "imports the reference number and edition from the cover", :aggregate_failures do
    expect(bibdata.docidentifier.first.content).to eq("ISO 99999-2:2025")
    expect([bibdata.edition.number, bibdata.edition.content])
      .to eq(["2", "Second edition"])
  end

  it "keeps the publication and file dates distinct" do
    expect(bibdata.date.map { |date| [date.type, date.at.to_s] }).to eq(
      [["published", "2025-03"], ["created", "2025-02-01"],
       ["updated", "2025-03-11"]],
    )
  end

  it "reads the cover revision date" do
    expect(bibdata.version.first.content).to eq("2025-03-10")
  end

  it "uses the core title when the custom and styled titles are absent" do
    expect(import("").bibdata.title("en").find { |t| t.type == "main" }.content)
      .to eq("Synthetic core title")
  end

  it "uses the cached cover title when it comes from a document property field" do
    expect(titles_for(import(cover).bibdata, "en")["title-main"])
      .to eq("Cover main")
  end

  it "uses the styled titles when custom title properties are absent" do
    body = cover + styled("MainTitle1", "Series — Main title —") + styled("MainTitle2", "Part 2: Component")
    titles = import(body).bibdata.title

    expect(titles.map(&:content)).to eq(["Series", "Main title", "Component", "Series — Main title — Component"])
  end

  it "imports foreword paragraphs in order without TOC or reference results", :aggregate_failures do
    body = toc + styled("ForewordTitle", "Foreword") + foreword + styled("ForewordText", "Second paragraph.")
    section = import(body).preface.foreword.first

    expect(section.title.text).to eq(["Foreword"])
    expect(section.paragraphs.map(&:text)).to eq([["See the introduction."], ["Second paragraph."]])
  end

  it "exports the imported edition as a number" do
    properties = Metanorma::Iso::Docx::DocumentProperties.new(document).build
    edition = properties.properties.find { |property| property.name == "ident-edition" }

    expect(edition.value).to eq("2")
  end

  it "preserves smart tag text in its place in the foreword" do
    runs = '<w:r><w:t xml:space="preserve">A </w:t></w:r><w:smartTag w:uri="urn:test" w:element="city"><w:r><w:t>Geneva</w:t></w:r></w:smartTag><w:r><w:t xml:space="preserve"> B</w:t></w:r>'
    doc = import(OsdDocxBuilder.paragraph("ForewordText", runs))

    expect(doc.preface.foreword.first.paragraphs.first.text).to eq(["A Geneva B"])
  end

  it "reads the cover title from an inline content control" do
    control = "<w:sdt><w:sdtContent><w:r><w:t>SDT main</w:t></w:r></w:sdtContent></w:sdt>"
    title = titles_for(import(OsdDocxBuilder.paragraph("CoverTitleA1", control)).bibdata, "en")

    expect(title["title-main"]).to eq("SDT main")
  end

  it "removes and normalizes one-letter language suffixes" do
    refs = %w[E F].map { |code| import(styled("zzCoverlarge", "ISO 2533:1975(#{code})")).bibdata }

    expect(refs.map { |bib| [bib.docidentifier.first.content, bib.language.first] }).to eq(
      [["ISO 2533:1975", "en"], ["ISO 2533:1975", "fr"]],
    )
  end

  it "removes the French part label from both title forms" do
    body = styled("zzCoverlarge", "ISO 99999-2:2025(fr)") + styled("MainTitle1", "Intro — Principal —") +
      styled("MainTitle2", "Partie 2: Composant")
    title = titles_for(import(body).bibdata, "fr")

    expect([title["title-part"], title["main"]]).to eq(["Composant", "Intro — Principal — Composant"])
  end

  it "recovers a part title from a three-segment main title" do
    title = titles_for(import(styled("MainTitle1", "Intro — Main — Part 1: Thing")).bibdata, "en")

    expect([title["title-part"], title["main"]]).to eq(["Thing", "Intro — Main — Thing"])
  end
end
