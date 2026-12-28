# frozen_string_literal: true

require "bundler/setup"
require "metanorma/iso/document"

RSpec.describe Metanorma::Iso::Document::Metadata::AbstractTitle do
  def parse_title(content)
    xml = "<metanorma><bibdata><title>#{content}</title></bibdata></metanorma>"
    Metanorma::Iso::Document::Root.from_xml(xml).bibdata.titles.items.first
  end

  def title_xml(title)
    Metanorma::Iso::Document::Metadata::IsoBibliographicItem
      .new(titles: [title]).to_xml
  end

  it "retains a value supplied through the constructor", :aggregate_failures do
    title = described_class.new(value: "Plain title")

    expect(title.value).to eq("Plain title")
    expect(Nokogiri::XML(title_xml(title)).at_xpath("//title").text).to eq("Plain title")
  end

  it "round-trips the plain value through JSON", :aggregate_failures do
    title = described_class.from_json('{"value":"Plain title"}')

    expect(title.value).to eq("Plain title")
    expect(JSON.parse(title.to_json)["value"]).to eq("Plain title")
  end

  it "omits value from JSON for a title built without content" do
    expect(JSON.parse(described_class.new.to_json)).to eq({})
  end

  it "retains metadata when serializing a contentless title subclass" do
    title = Metanorma::Iso::Document::Metadata::TitleMain.new(language: "en")

    expect(JSON.parse(title.to_json)).to eq("language" => "en")
  end

  it "keeps an absent JSON value absent on serialization" do
    title = described_class.from_json('{"_type":"main"}')

    expect(JSON.parse(title.to_json)).to eq("_type" => "main")
  end

  it "omits a null JSON value on serialization" do
    title = described_class.from_json('{"value":null}')

    expect(JSON.parse(title.to_json)).to eq({})
  end

  it "retains an explicitly empty JSON value on serialization" do
    title = described_class.from_json('{"value":""}')

    expect(JSON.parse(title.to_json)).to eq("value" => "")
  end

  context "with a mixed title parsed from XML" do
    let(:json) do
      xml = '<metanorma><bibdata><title type="main" language="en">' \
            "M<sup>3</sup>AAWG</title></bibdata></metanorma>"
      Metanorma::Iso::Document::Root.from_xml(xml).bibdata.titles.items.first.to_json
    end

    it "writes the full plain text and title attributes to JSON" do
      expect(JSON.parse(json)).to eq(
        "_type" => "main", "language" => "en", "value" => "M3AAWG",
      )
    end

    it "restores the title text from JSON", :aggregate_failures do
      restored = described_class.from_json(json)
      expect(restored.value).to eq("M3AAWG")
      expect(Nokogiri::XML(title_xml(restored)).at_xpath("//title").text)
        .to eq("M3AAWG")
    end
  end

  it "replaces mixed content when assigning a plain value", :aggregate_failures do
    title = parse_title("M<sup>3</sup>AAWG")
    title.value = "Replacement"

    expect(title.value).to eq("Replacement")
    expect(Nokogiri::XML(title_xml(title)).at_xpath("//title").text).to eq("Replacement")
    expect(title.sup).to be_empty
  end

  it "clears a parsed title when assigning nil" do
    title = parse_title("M<sup>3</sup>AAWG")
    title.value = nil

    expect(Nokogiri::XML(title_xml(title)).at_xpath("//title").text).to eq("")
  end

  it "includes footnote text" do
    expect(parse_title('A<fn reference="1"><p>Note</p></fn>B').value)
      .to eq("ANoteB")
  end

  it "includes equation text" do
    expect(parse_title('A<stem type="AsciiMath"><asciimath>x</asciimath></stem>B').value)
      .to eq("AxB")
  end

  it "keeps text around a nested subscript in order" do
    expect(parse_title("A<sub>x<sub>2</sub>y</sub>B").value).to eq("Ax2yB")
  end

  it "keeps repeated and nested inline text in document order", :aggregate_failures do
    title = parse_title("A<sup>1</sup>B<em>C<strong>D</strong>E</em>" \
                        "F<sup>2</sup>G<sub>3</sub><tt>H</tt>")

    expect(title.value).to eq("A1BCDEF2G3H")
    expect(Nokogiri::XML(title_xml(title)).at_xpath("//title").text)
      .to eq(title.value)
  end
end
