# frozen_string_literal: true

require "spec_helper"

RSpec.describe "bibdata edition with localised copies" do
  # The shape of IhoBibliographicItem and its root. The real ones are in
  # metanorma-iho, which depends on this gem, so they cannot be loaded here.
  iho_item = Class.new(Metanorma::Iso::Document::Metadata::IsoBibliographicItem) do
    attribute :series, Metanorma::Document::Relaton::SeriesType,
              collection: true

    xml do
      element "bibdata"
      map_element "series", to: :series
    end
  end

  iho_root = Class.new(Lutaml::Model::Serializable) do
    include Metanorma::Standoc::Document::RootAttributes

    attribute :bibdata, iho_item
    attribute :preface, Metanorma::Standoc::Document::Sections::Preface
    attribute :sections, Metanorma::Standoc::Document::Sections::Sections
    attribute :annex, Metanorma::Standoc::Document::Sections::AnnexSection,
              collection: true

    xml do
      element "metanorma"
      namespace Metanorma::Standoc::Document::Namespace
      Metanorma::Standoc::Document::RootXmlMapping.apply(self)
    end
  end

  xml = <<~XML
    <metanorma xmlns="https://www.metanorma.org/ns/standoc">
      <bibdata type="standard">
        <edition language="fr">deuxième édition</edition>
        <edition>2</edition>
        <edition language="en">second edition</edition>
      </bibdata>
    </metanorma>
  XML

  { "ISO" => Metanorma::Iso::Document::Root, "IHO" => iho_root }
    .each do |flavor, root|
    it "gives Liquid the unlocalised edition of an #{flavor} document" do
      bibdata = root.from_xml(xml).bibdata
      template = "{{ b.edition.content }}|{{ b.edition.language }}|" \
                 "{{ b.edition_display }}"

      expect(Liquid::Template.parse(template).render("b" => bibdata.to_liquid))
        .to eq("2||Second edition")
    end
  end

  it "writes every copy back" do
    out = Metanorma::Iso::Document::Root.from_xml(xml).to_xml
    editions = Nokogiri::XML(out).xpath("//*[local-name() = 'edition']")

    expect(editions.map { |e| [e["language"], e.text] })
      .to eq([["fr", "deuxième édition"], [nil, "2"],
              ["en", "second edition"]])
  end

  it "writes an edition set in code, replacing the copies read" do
    edition = Metanorma::Document::Relaton::Edition
    built = Metanorma::Iso::Document::Metadata::IsoBibliographicItem
      .new(edition: edition.new(content: "3"))
    parsed = Metanorma::Iso::Document::Root.from_xml(xml).bibdata

    expect(built.to_xml).to include("<edition>3</edition>")
    parsed.edition = edition.new(content: "4")
    expect(parsed.edition.content).to eq("4")
    expect(parsed.to_xml.scan(/<edition[^<]*</)).to eq(["<edition>4<"])
    parsed.edition = nil
    expect(parsed.to_xml).not_to include("<edition")
  end

  it "numbers the covers from a copy when the plain edition is words" do
    words = xml.sub(%r{<edition language="fr">.*</edition>\n}, "")
      .sub("<edition>2</edition>", "<edition language=\"de\">2</edition>")
      .sub("<edition language=\"en\">", "<edition>")
      .sub("<bibdata type=\"standard\">",
           "\\0<language>ru</language>")
    bibdata = Metanorma::Iso::Document::Root.from_xml(words).bibdata
    renderer = IsoDoc::Iso::Docx::CoverRenderer.allocate

    expect(bibdata.edition.content).to eq("second edition")
    expect(bibdata.cover_edition_display).to eq("Second edition")
    expect(renderer.send(:edition_text, bibdata)).to eq("2nd edition")
  end

  it "accepts the whole list as edition:, and keeps the DOCX number" do
    edition = Metanorma::Document::Relaton::Edition
    list = [edition.new(content: "2"),
            edition.new(content: "second edition", language: "en")]
    built = Metanorma::Iso::Document::Metadata::IsoBibliographicItem
      .new(edition: list)

    expect(built.edition.content).to eq("2")
    expect(built.to_xml.scan("<edition").size).to eq(2)
    words = [edition.new(content: "2"), edition.new(content: "second")]
    words.first.define_singleton_method(:numberonly) { "true" }
    built = Metanorma::Iso::Document::Metadata::IsoBibliographicItem
      .new(edition: words)
    properties = IsoDoc::Iso::Docx::DocumentProperties.allocate
    properties.instance_variable_set(:@bib, built)
    expect(built.edition.content).to eq("second")
    expect(properties.send(:ident_edition)).to eq(2)
  end

  it "keeps the localised wording on the DOCX cover" do
    bibdata = Metanorma::Iso::Document::Root.from_xml(xml).bibdata
    renderer = IsoDoc::Iso::Docx::CoverRenderer.allocate

    expect(renderer.send(:edition_text, bibdata)).to eq("Second edition")
  end
end
