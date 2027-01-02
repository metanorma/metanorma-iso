# frozen_string_literal: true

require "spec_helper"
require "metanorma/iso/docx"
require "metanorma/iho/document"

RSpec.describe Metanorma::Iso::Document::Metadata::IsoBibliographicItem do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc">
        <bibdata type="standard">
          <edition language="fr">deuxième édition</edition>
          <edition>2</edition>
          <edition language="en">second edition</edition>
        </bibdata>
      </metanorma>
    XML
  end

  let(:parsed) { Metanorma::Iso::Document::Root.from_xml(xml).bibdata }
  let(:edition) { Metanorma::Document::Relaton::Edition }
  let(:renderer) { Metanorma::Iso::Docx::CoverRenderer.new(nil, nil) }

  roots = { "ISO" => Metanorma::Iso::Document::Root,
            "IHO" => Metanorma::Iho::Document::Root }
  roots.each do |flavor, root|
    it "gives Liquid the unlocalised edition of an #{flavor} document" do
      bibdata = root.from_xml(xml).bibdata
      template = "{{ bibdata.edition.content }}|{{ bibdata.edition.language }}|" \
                 "{{ bibdata.edition_display }}"

      expect(Liquid::Template.parse(template).render("bibdata" => bibdata.to_liquid))
        .to eq("2||Second edition")
    end

    it "keeps the first language when every #{flavor} edition is localised" do
      localised = xml.sub("<edition>2</edition>", "")
      bibdata = root.from_xml(localised).bibdata

      expect(bibdata.edition).to have_attributes(language: "fr", content: "deuxième édition")
    end

    it "treats an empty #{flavor} language as unlocalised" do
      document = root.from_xml(xml.sub("<edition>", '<edition language="">'))
      expect(document.bibdata.edition.content).to eq("2")
    end

    it "keeps the selected #{flavor} wording on the HTML cover even with a localised number" do
      copies = xml.sub("deuxième édition", "2").sub("<edition>2</edition>",
                                                    "<edition>2nd revised edition</edition>")
      bibdata = root.from_xml(copies).bibdata
      template = Liquid::Template.parse("{{ bibdata.edition_display }}")

      expect(template.render("bibdata" => bibdata.to_liquid)).to eq("2nd revised edition")
    end

    it "writes every copy back for #{flavor}" do
      out = root.from_xml(xml).to_xml
      editions = Nokogiri::XML(out).xpath("//*[local-name() = 'edition']")

      expect(editions.map { |e| [e["language"], e.text] })
        .to eq([["fr", "deuxième édition"], [nil, "2"],
                ["en", "second edition"]])
    end
  end

  it "writes a single edition supplied to the constructor" do
    built = described_class.new(edition: edition.new(content: "3"))
    expect(built.to_xml).to include("<edition>3</edition>")
  end

  it "accepts edition attributes as a hash" do
    built = described_class.new(edition: { content: "3" })
    expect(built.to_xml).to include("<edition>3</edition>")
  end

  it "replaces all parsed copies on assignment", :aggregate_failures do
    parsed.edition = edition.new(content: "4")
    expect(parsed.edition.content).to eq("4")
    expect(parsed.to_xml.scan(/<edition[^<]*</)).to eq(["<edition>4<"])
  end

  it "clears every copy on assignment of nil" do
    parsed.edition = nil
    expect(parsed.to_xml).not_to include("<edition")
  end

  it "keeps the localised copies when editing the selected edition in place" do
    parsed.edition.content = "5"
    editions = Nokogiri::XML(parsed.to_xml).xpath("//*[local-name() = 'edition']")
    expect(editions.map(&:text)).to eq(["deuxième édition", "5", "second edition"])
  end

  context "when only a localised copy has the number" do
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc">
          <bibdata type="standard">
            <edition language="de">2</edition>
            <edition>second edition</edition>
            <language>ru</language>
          </bibdata>
        </metanorma>
      XML
    end

    it "uses the plain wording on the HTML cover", :aggregate_failures do
      expect(parsed.edition.content).to eq("second edition")
      expect(parsed.cover_edition_display).to eq("Second edition")
    end

    it "preserves wording that cannot be reconstructed from the number" do
      revised = Metanorma::Iso::Document::Root.from_xml(xml.sub("second edition", "revised edition"))
      expect(revised.bibdata.cover_edition_display).to eq("Revised edition")
    end

    it "numbers the DOCX cover from the localised copy" do
      expect(renderer.send(:edition_text, parsed)).to eq("2nd edition")
    end
  end

  it "accepts the whole list as edition:", :aggregate_failures do
    list = [edition.new(content: "2"),
            edition.new(content: "second edition", language: "en")]
    built = described_class.new(edition: list)
    expect(built.edition.content).to eq("2")
    expect(built.to_xml.scan("<edition").size).to eq(2)
  end

  context "with a number-only edition before the plain wording" do
    let(:built) do
      number = edition.new(content: "2")
      number.define_singleton_method(:numberonly) { "true" }
      described_class.new(edition: [number, edition.new(content: "second")])
    end

    it "selects the wording for the cover" do
      expect(built.edition.content).to eq("second")
    end

    it "keeps the number in the DOCX properties" do
      document = Metanorma::Iso::Document::Root.new(bibdata: built)
      properties = Metanorma::Iso::Docx::DocumentProperties.new(document)
      expect(properties.send(:ident_edition)).to eq(2)
    end
  end

  it "keeps the localised wording on the DOCX cover" do
    expect(renderer.send(:edition_text, parsed)).to eq("Second edition")
  end
end
