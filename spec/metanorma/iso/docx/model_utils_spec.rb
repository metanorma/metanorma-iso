# frozen_string_literal: true

require_relative "spec_helper"

RSpec.describe Metanorma::Iso::Docx::ModelUtils do
  # Create a test class that includes the module
  let(:utilizer) do
    Class.new do
      include Metanorma::Iso::Docx::ModelUtils
    end.new
  end

  describe "#extract_texts" do
    it "returns text from model objects" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Title</fmt-title>
            <p>Plain text paragraph.</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para = root.preface.foreword.first.paragraphs.first
      texts = utilizer.extract_texts(para)
      expect(texts).to include("Plain text paragraph.")
    end
  end

  describe "#collect_text" do
    it "returns string unchanged" do
      expect(utilizer.collect_text("hello")).to eq("hello")
    end

    it "extracts text from model objects" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>Title</fmt-title>
            <p>Plain text paragraph.</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para = root.preface.foreword.first.paragraphs.first
      expect(utilizer.collect_text(para)).to eq("Plain text paragraph.")
    end

    it "returns empty string for nil" do
      expect(utilizer.collect_text(nil)).to eq("")
    end
  end

  describe "#ordered?" do
    it "returns true for model objects with element_order" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>T</fmt-title>
            <p>c</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para = root.preface.foreword.first.paragraphs.first
      expect(utilizer.ordered?(para)).to be(true)
    end

    it "returns false for strings" do
      expect(utilizer.ordered?("text")).to be(false)
    end

    it "returns false for nil" do
      expect(utilizer.ordered?(nil)).to be(false)
    end
  end

  describe "#each_ordered_element" do
    it "yields text and element pairs in document order" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>T</fmt-title>
            <p>Hello <em>world</em> end</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      para = root.preface.foreword.first.paragraphs.first

      items = []
      utilizer.each_ordered_element(para) { |type, obj| items << [type, obj] }

      expect(items.length).to eq(3)
      expect(items[0][0]).to eq(:text)
      expect(items[0][1]).to eq("Hello ")
      expect(items[1][0]).to eq(:element)
      expect(items[1][1]).to be_a(Metanorma::Document::Components::Inline::EmRawElement)
      expect(items[2][0]).to eq(:text)
      expect(items[2][1]).to eq(" end")
    end

    it "caches element mapping per model class" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <foreword id="fw">
            <fmt-title>T</fmt-title>
            <p>first</p>
            <p>second</p>
          </foreword>
        </preface>
      INNER
      root = parse_iso_document(xml)
      paras = root.preface.foreword.first.paragraphs
      expect(paras.size).to eq(2)

      cache = Metanorma::Iso::Docx::ModelUtils::ELEMENT_MAPPING_CACHE
      cache.clear

      utilizer.each_ordered_element(paras[0]) { |_| }
      klass = paras[0].class
      expect(cache).to have_key(klass)

      cached_before = cache[klass]
      utilizer.each_ordered_element(paras[1]) { |_| }
      expect(cache[klass]).to equal(cached_before)
    end

    context "without a block" do
      let(:para) do
        xml = minimal_iso_xml(<<~INNER)
          <preface>
            <foreword id="fw">
              <fmt-title>T</fmt-title>
              <p>Hello <em>world</em> end</p>
            </foreword>
          </preface>
        INNER
        parse_iso_document(xml).preface.foreword.first.paragraphs.first
      end

      it "returns an enumerator" do
        expect(utilizer.each_ordered_element(para)).to be_a(Enumerator)
      end

      it "enumerates text and elements in order by default" do
        enum = utilizer.each_ordered_element(para)
        expect(enum.map { |type, _| type }).to eq(%i[text element text])
      end

      it "applies allow_filter when the enumerator is consumed" do
        enum = utilizer.each_ordered_element(para, allow_filter: [])
        expect(enum.to_a).to eq([[:text, "Hello "], [:text, " end"]])
      end
    end
  end

  describe "#parse_model_with_ordering" do
    # lutaml-model 0.8.180 fixed title loss under leptris
    # (lutaml/lutaml-model#1163); the scoped leptris parse stays the
    # entry point so a process-wide adapter switch cannot change the engine.
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="iso">
        <bibdata type="standard">
        <title language="en" type="title-main">Main T</title>
        </bibdata>
        <preface><foreword id="fw"><fmt-title>T</fmt-title><p>Hello <em>world</em> end</p></foreword></preface>
        <sections><clause id="c1"><fmt-title>C</fmt-title><p>x</p></clause></sections>
        </metanorma>
      XML
    end
    let(:root_class) { Metanorma::Iso::Document::Root }

    def under_leptris(&)
      Lutaml::Model::AdapterScope.with(xml: :leptris, &)
    end

    def english_main_title(root)
      root.bibdata.title.find { |t| t.language == "en" && t.type == "title-main" }&.content
    end

    # lutaml 0.12.49 records element_order for every plan-hydrated model,
    # so a plain from_xml under leptris is ordered too; the scoped parse
    # stays the single entry point (the process-wide adapter may differ).
    it "keeps titles and records element_order with plain from_xml under leptris",
       :aggregate_failures do
      root = under_leptris { root_class.from_xml(xml) }

      expect(utilizer.ordered?(root)).to be(true)
      expect(english_main_title(root)).to eq("Main T")
    end

context "when parsed with ordering" do
  let(:root) do
    under_leptris { utilizer.parse_model_with_ordering(root_class, xml) }
  end

  it "populates element_order on the document sections" do
    foreword = root.preface.foreword.first
    expect(utilizer.ordered?(foreword)).to be(true)
  end

  it "walks a section through element_order" do
    elements = []
    utilizer.each_ordered_element(root.preface.foreword.first) do |type, obj|
      elements << obj.class if type == :element
    end
    expect(elements.join(" ")).to include("FmtTitleElement")
    expect(elements.join(" ")).to include("ParagraphBlock")
  end

  it "keeps the bibdata titles" do
    expect(english_main_title(root)).to eq("Main T")
  end

  it "populates element_order on mixed inline paragraph content" do
    paragraph = root.preface.foreword.first.paragraphs.first
    expect(utilizer.ordered?(paragraph)).to be(true)
  end
end
  end

  describe "#parse_dimension" do
    it "converts pt to twips" do
      expect(utilizer.parse_dimension("10pt")).to eq(200)
    end

    it "converts px to EMU" do
      expect(utilizer.parse_dimension("100px")).to eq(952_500)
    end

    it "converts cm to EMU" do
      expect(utilizer.parse_dimension("1cm")).to eq(360_000)
    end

    it "converts in to EMU" do
      expect(utilizer.parse_dimension("1in")).to eq(914_400)
    end

    it "converts bare numbers" do
      expect(utilizer.parse_dimension("500")).to eq(500)
    end

    it "returns nil for nil" do
      expect(utilizer.parse_dimension(nil)).to be_nil
    end
  end

  describe "#parse_twips" do
    it "returns integer for bare numbers" do
      expect(utilizer.parse_twips("5000")).to eq(5000)
    end

    it "delegates to parse_dimension for CSS values" do
      expect(utilizer.parse_twips("1in")).to eq(914_400)
    end

    it "returns nil for nil" do
      expect(utilizer.parse_twips(nil)).to be_nil
    end
  end
end
