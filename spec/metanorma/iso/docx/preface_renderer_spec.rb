# frozen_string_literal: true

require_relative "spec_helper"

RSpec.describe Metanorma::Iso::Docx::PrefaceRenderer do
  let(:adapter) { build_adapter }

  it "renders foreword title with ForewordTitle style" do
    xml = minimal_iso_xml(<<~INNER)
      <preface>
        <foreword id="fw" obligation="informative">
          <title>Foreword</title>
          <p>ISO draws attention to ...</p>
        </foreword>
      </preface>
      <sections><clause id="c1"><title>Scope</title><p>Body.</p></clause></sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      foreword_paras = pkg.document.body.paragraphs.select do |p|
        para_style_value(p) == "ForewordTitle"
      end

      expect(foreword_paras.length).to eq(1),
                                       "foreword title should be styled with 'ForewordTitle' style"

      text = foreword_paras.first.runs.map { |r| r.text || "" }.join
      expect(text).to include("Foreword")
    end
  end

  it "renders introduction title with IntroTitle style" do
    xml = minimal_iso_xml(<<~INNER)
      <preface>
        <introduction id="intro" obligation="informative">
          <title>Introduction</title>
          <p>Some intro text.</p>
        </introduction>
      </preface>
      <sections><clause id="c1"><title>Scope</title><p>Body.</p></clause></sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      intro_paras = pkg.document.body.paragraphs.select do |p|
        para_style_value(p) == "IntroTitle"
      end

      expect(intro_paras.length).to eq(1),
                                    "introduction title should be styled with 'IntroTitle' style"
    end
  end

  it "skips preface clauses whose type is toc" do
    xml = minimal_iso_xml(<<~INNER)
      <preface>
        <foreword id="fw" obligation="informative">
          <title>Foreword</title>
          <p>Foreword body.</p>
        </foreword>
        <clause id="toc-clause" type="toc">
          <title>Table of Contents</title>
          <p>Should not render twice.</p>
        </clause>
      </preface>
      <sections><clause id="c1"><title>Scope</title><p>Body.</p></clause></sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      body_text = pkg.document.body.paragraphs.map do |p|
        p.runs.map { |r| r.text || "" }.join
      end.join

      expect(body_text).not_to include("Should not render twice."),
                               "preface TOC clause should not be re-rendered (TocBuilder owns it)"
    end
  end

  describe "abstract" do
    let(:abstract_xml) do
      minimal_iso_xml(<<~INNER)
        <preface>
          <abstract id="abs">
            <title>Abstract</title>
            <p>Abstract paragraph text.<fn reference="1"><p>Abstract footnote body.</p></fn></p>
            <table id="abs-t1"><thead><tr><th>HeadA</th><th>HeadB</th></tr></thead>
              <tbody><tr><td>CellOne</td><td>CellTwo</td></tr></tbody></table>
            <ul id="abs-ul"><li><p>ListItemOne</p></li><li><p>ListItemTwo</p></li></ul>
          </abstract>
        </preface>
        <sections><clause id="c1"><title>Scope</title><p>Body.</p></clause></sections>
      INNER
    end
    let(:document) { part(abstract_xml, "word/document.xml") }
    let(:footnotes) { part(abstract_xml, "word/footnotes.xml") }

    def part(xml, name)
      Dir.mktmpdir do |dir|
        path = File.join(dir, "o.docx")
        adapter.convert(xml, path)
        Zip::File.open(path) { |zip| zip.read(name) }
      end
    end

    it "renders the title in the foreword title style" do
      expect(document).to match(%r{ForewordTitle.*?Abstract</w:t>}m)
    end

    it "renders the paragraph" do
      expect(document).to include("Abstract paragraph text.")
    end

    it "renders the table" do
      expect(document).to match(/<w:tbl>.*HeadA.*CellTwo/m)
    end

    it "renders the list" do
      expect(document).to match(/ListItemOne.*ListItemTwo/m)
    end

    it "references the footnote in the body" do
      expect(document).to include("w:footnoteReference")
    end

    it "writes the footnote body to footnotes.xml" do
      expect(footnotes).to include("Abstract footnote body.")
    end
  end

  describe "source order" do
    let(:markers) { %w[ClauseFirstBody AbstractSecondBody ForewordThirdBody IntroFourthBody] }
    let(:xml) do
      minimal_iso_xml(<<~INNER)
        <preface>
          <clause id="ack" obligation="informative"><title>Acknowledgements</title><p>ClauseFirstBody.</p></clause>
          <abstract id="abs"><title>Abstract</title><p>AbstractSecondBody.</p></abstract>
          <foreword id="fw" obligation="informative"><title>Foreword</title><p>ForewordThirdBody.</p></foreword>
          <introduction id="intro" obligation="informative"><title>Introduction</title><p>IntroFourthBody.</p></introduction>
        </preface>
        <sections><clause id="c1"><title>Scope</title><p>Body.</p></clause></sections>
      INNER
    end

    # Marker found in each paragraph, in document order (nil paragraphs dropped).
    def markers_in_order(pkg)
      pkg.document.body.paragraphs.filter_map do |p|
        text = p.runs.map { |r| r.text || "" }.join
        markers.find { |m| text.include?(m) }
      end
    end

    it "keeps a clause and the abstract before the foreword, each rendered once" do
      convert_and_extract(adapter, xml) do |pkg|
        expect(markers_in_order(pkg)).to eq(markers)
      end
    end
  end

  it "renders non-toc preface clauses via dispatcher" do
    xml = minimal_iso_xml(<<~INNER)
      <preface>
        <foreword id="fw" obligation="informative">
          <title>Foreword</title>
          <p>Foreword body.</p>
        </foreword>
        <clause id="ack" obligation="informative">
          <title>Acknowledgements</title>
          <p>Special thanks.</p>
        </clause>
      </preface>
      <sections><clause id="c1"><title>Scope</title><p>Body.</p></clause></sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      body_text = pkg.document.body.paragraphs.map do |p|
        p.runs.map { |r| r.text || "" }.join
      end.join

      expect(body_text).to include("Special thanks."),
                           "non-toc preface clause body should render"
    end
  end

  it "renders related designations from their presentation only" do
    xml = minimal_iso_xml(<<~INNER)
      <sections><clause id="c1"><title>Scope</title>
        <p>See: <semx element="related" source="r"><preferred id="p"><expression><name>raw term</name></expression></preferred><fmt-preferred><semx element="preferred" source="p"><strong>shown term</strong></semx></fmt-preferred></semx>.</p>
      </clause></sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      text = pkg.document.body.paragraphs
        .flat_map { |p| p.runs.map { |r| r.text.to_s } }.join
      expect(text).to include("shown term")
      expect(text).not_to include("<expression")
    end
  end

  describe "a preface section added by a flavor's root_class" do
    let(:flavor_adapter) do
      preface = Class.new(Metanorma::Iso::Document::Sections::IsoPreface) do
        attribute :acknowledgements,
                  Metanorma::Standoc::Document::Sections::ContentSection
        xml do
          element "preface"
          ordered
          map_element "acknowledgements", to: :acknowledgements
        end
      end
      root = Class.new(Metanorma::Iso::Document::Root) do
        attribute :preface, preface
      end
      Class.new(Metanorma::Iso::Docx::Adapter) do
        define_method(:root_class) { root }
        private :root_class
      end.new
    end

    it "renders acknowledgements" do
      xml = minimal_iso_xml(<<~INNER)
        <preface>
          <acknowledgements id="ack"><title>Acknowledgements</title><p>Special thanks.</p></acknowledgements>
        </preface>
        <sections><clause id="c1"><title>Scope</title><p>Body.</p></clause></sections>
      INNER

      convert_and_extract(flavor_adapter, xml) do |pkg|
        texts = pkg.document.body.paragraphs
          .map { |p| [para_style_value(p), p.runs.map { |r| run_text(r) }.join] }
        expect(texts).to include(["IntroTitle", "Acknowledgements"])
        expect(texts.map(&:last)).to include("Special thanks.")
      end
    end
  end
end
