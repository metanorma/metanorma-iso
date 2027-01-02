# frozen_string_literal: true

require "spec_helper"
require "metanorma/iso/docx"
require "metanorma/iso/html"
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

  describe "bibdata without an edition" do
    let(:bibdata) { described_class.new(type: "standard") }

    it "has no edition when constructed directly" do
      expect(bibdata.edition).to be_nil
    end

    it "has no edition when read from YAML" do
      expect(described_class.from_yaml("type: standard\n").edition).to be_nil
    end

    it "has no edition when read from a hash" do
      expect(described_class.from_hash("type" => "standard").edition).to be_nil
    end

    it "has no edition when read from JSON" do
      expect(described_class.from_json('{"type":"standard"}').edition).to be_nil
    end

    it "omits the HTML cover label" do
      expect(bibdata.cover_edition_display).to be_nil
    end

    it "renders both Liquid cover fields as blank" do
      template = Liquid::Template.parse("[{{ bibdata.edition.content }}|{{ bibdata.edition_display }}]")
      expect(template.render("bibdata" => bibdata.to_liquid)).to eq("[|]")
    end

    it "omits the DOCX cover label" do
      expect(renderer.send(:edition_text, bibdata)).to be_nil
    end

    it "omits the DOCX edition property" do
      document = Metanorma::Iso::Document::Root.new(bibdata: bibdata)
      properties = Metanorma::Iso::Docx::DocumentProperties.new(document)
      expect(properties.send(:ident_edition)).to be_nil
    end
  end

  describe "flavor-specific bibdata attributes" do
    let(:flavor) do
      Class.new(described_class) do
        attribute :extra, :string

        xml do
          element "bibdata"
          map_element "extra", to: :extra
        end
      end
    end

    def fields
      { "docnumber" => "1", "extra" => "x", "edition" => [{ "content" => "2" }] }
    end

    it "reads subclass attributes from YAML" do
      expect(flavor.from_yaml(fields.to_yaml).extra).to eq("x")
    end

    it "reads subclass attributes from hashes" do
      expect(flavor.from_hash(fields).extra).to eq("x")
    end

    it "writes subclass attributes alongside the edition list in YAML" do
      expect(YAML.safe_load(flavor.new(fields).to_yaml)).to eq(fields)
    end

    it "writes subclass attributes alongside the edition list in hashes" do
      expect(flavor.new(fields).to_hash).to eq(fields)
    end
  end

  describe "ISO HTML cover from semantic XML" do
    def cover_labels(value, options = {})
      source = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/iso" type="semantic">
          <bibdata type="standard">
            <title language="en">Cover example</title>
            <docidentifier type="ISO">ISO 123</docidentifier>
            <edition>#{value}</edition>
            <language>en</language>
          </bibdata>
          <sections/>
        </metanorma>
      XML
      presentation = IsoDoc::Iso::PresentationXMLConvert.new(options).convert("test", source, true)
      document = Metanorma::Iso::Document::Root.from_xml(presentation)
      html = Metanorma::Html::Generator.generate(document)
      Nokogiri::HTML(html).css("p.cover-doc-id").map { |node| node.text.strip }
    end

    ["1.0.0", "1.2", "2nd revised"].each do |value|
      it "uses the generated English label for #{value}" do
        expect(cover_labels(value)).to include("Edition #{value}")
      end
    end

    { "1.2" => "Version 1.2", "2A" => "Version 2a" }.each do |value, label|
      it "uses the customised English edition label for #{value}" do
        expect(cover_labels(value, i18nyaml: "spec/assets/edition_cardinal.yaml"))
          .to include(label)
      end
    end
  end

  describe "edition collections in bibdata" do
    let(:copies) do
      [
        { "language" => "fr", "content" => "deuxième édition" },
        { "content" => "2" },
        { "language" => "en", "content" => "second edition" },
      ]
    end

    it "reads the edition list from YAML" do
      bibdata = described_class.from_yaml("---\ntype: standard\nedition:\n- content: '2'\n")
      expect(bibdata.to_xml).to include("<edition>2</edition>")
    end

    it "reads the edition list from a hash" do
      attributes = { "type" => "standard", "edition" => [{ "content" => "2" }] }
      expect(described_class.from_hash(attributes).to_xml).to include("<edition>2</edition>")
    end

    it "writes all copies under the original edition key in YAML" do
      expect(YAML.safe_load(parsed.to_yaml)).to eq("type" => "standard", "edition" => copies)
    end

    it "writes all copies under the original edition key in a hash" do
      expect(parsed.to_hash).to eq("type" => "standard", "edition" => copies)
    end
  end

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

    context "with a numeric French edition in an #{flavor} document" do
      def render_editions(root, value, english: nil)
        source = <<~XML
          <metanorma xmlns="https://www.metanorma.org/ns/standoc">
            <bibdata type="standard">
              <edition language="fr">2</edition>
              <edition>#{value}</edition>
              #{%(<edition language="en">#{english}</edition>) if english}
            </bibdata>
          </metanorma>
        XML
        bibdata = root.from_xml(source).bibdata
        template = Liquid::Template.parse("{{ bibdata.edition.content }}|{{ bibdata.edition_display }}")
        template.render("bibdata" => bibdata.to_liquid)
      end

      it "keeps the publisher's English label for a decimal edition" do
        expect(render_editions(root, "1.2", english: "version 1.2"))
          .to eq("1.2|Version 1.2")
      end

      it "keeps revision details in the selected edition and the English wording on the cover" do
        expect(render_editions(root, "2nd revised edition", english: "second edition"))
          .to eq("2nd revised edition|Second edition")
      end

      it "uses the selected wording on the cover without an English label" do
        expect(render_editions(root, "2nd revised edition"))
          .to eq("2nd revised edition|2nd revised edition")
      end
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
