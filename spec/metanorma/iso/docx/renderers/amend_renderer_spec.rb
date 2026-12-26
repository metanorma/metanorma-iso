# frozen_string_literal: true

require_relative "../spec_helper"

RSpec.describe Metanorma::Iso::Docx::Renderers::AmendRenderer do
  let(:adapter) { build_adapter }

  it "renders amend description paragraphs with BodyText style" do
    xml = minimal_iso_xml(<<~INNER)
      <sections>
        <clause id="c1">
          <title>Scope</title>
          <amend id="a1" change="modify">
            <description>
              <p>Replace &quot;5 %&quot; with &quot;10 %&quot;.</p>
            </description>
          </amend>
        </clause>
      </sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      body_text_paras = pkg.document.body.paragraphs.select do |p|
        para_style_value(p) == "BodyText"
      end

      expect(body_text_paras.length).to be >= 1,
        "expected at least one BodyText paragraph for amend description"

      text = body_text_paras.flat_map { |p| p.runs.map { |r| r.text || "" }.join }.join
      expect(text).to include("Replace"),
        "amend description text should appear in BodyText paragraph"
    end
  end

  context "with a replacement paragraph" do
    let(:xml) do
      minimal_iso_xml(<<~INNER)
        <sections>
          <clause id="c1">
            <title>Scope</title>
            <amend id="a2" change="modify">
              <description>
                <p>Replace the first sentence with the following:</p>
              </description>
              <newcontent>
                <p>The marking and labelling on the packaging shall clearly identify the type of rice.</p>
              </newcontent>
            </amend>
          </clause>
        </sections>
      INNER
    end

    let(:paragraphs) { convert_and_extract(adapter, xml) { |pkg| pkg.document.body.paragraphs } }

    it "renders amend newcontent as plain body text" do
      replacements = paragraphs.select do |paragraph|
        paragraph.runs.map { |run| run_text(run) }.join.include?("marking and labelling")
      end
      expect(replacements.map { |paragraph| para_style_value(paragraph) }).to eq(["BodyText"])
    end
  end

  it "renders description before newcontent" do
    xml = minimal_iso_xml(<<~INNER)
      <sections>
        <clause id="c1">
          <title>Scope</title>
          <amend id="a3" change="modify">
            <description>
              <p>Instruction text.</p>
            </description>
            <newcontent>
              <p>Replacement text.</p>
            </newcontent>
          </amend>
        </clause>
      </sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      paragraphs = pkg.document.body.paragraphs.map do |para|
        [para_style_value(para), para.runs.map { |run| run_text(run) }.join]
      end
      instructions = paragraphs.index(["BodyText", "Instruction text."])
      replacement = paragraphs.index(["BodyText", "Replacement text."])
      expect(instructions).to be < replacement
    end
  end

  it "renders amend with no newcontent gracefully" do
    xml = minimal_iso_xml(<<~INNER)
      <sections>
        <clause id="c1">
          <title>Scope</title>
          <amend id="a4" change="modify">
            <description>
              <p>Description only.</p>
            </description>
          </amend>
        </clause>
      </sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      a3_paras = pkg.document.body.paragraphs.select do |p|
        para_style_value(p) == "a3"
      end

      expect(a3_paras).to be_empty,
        "no newcontent should not produce a3 paragraphs"
    end
  end

  it "renders note inside amend newcontent via NoteRenderer" do
    xml = minimal_iso_xml(<<~INNER)
      <sections>
        <clause id="c1">
          <title>Scope</title>
          <amend id="a5" change="modify">
            <description>
              <p>Add the following note:</p>
            </description>
            <newcontent>
              <note>
                <p>Note text inside amend newcontent.</p>
              </note>
            </newcontent>
          </amend>
        </clause>
      </sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      styles = pkg.document.body.paragraphs.map { |p| para_style_value(p) }

      expect(styles).to include("Note"),
        "note inside amend newcontent should be rendered via NoteRenderer, " \
        "got styles: #{styles.inspect}"
    end
  end

  it "leaves amend zone after rendering (no style bleed)" do
    xml = minimal_iso_xml(<<~INNER)
      <sections>
        <clause id="c1">
          <title>Scope</title>
          <amend id="a6" change="modify">
            <description>
              <p>Amend description.</p>
            </description>
            <newcontent>
              <p>Amend newcontent.</p>
            </newcontent>
          </amend>
          <p>Body paragraph after amend.</p>
        </clause>
      </sections>
    INNER

    convert_and_extract(adapter, xml) do |pkg|
      paragraphs = pkg.document.body.paragraphs
      last_text = paragraphs.last.runs.map { |p| p.text || "" }.join

      expect(last_text).to include("Body paragraph after amend")

      last_style = para_style_value(paragraphs.last)
      expect(last_style).not_to eq("a3"),
        "amend newcontent style should not bleed into following body paragraph"
      expect(last_style).to eq("BodyText"),
        "body paragraph after amend should use the body style"
    end
  end

  # Presentation XML (Amd rice-2023 final) writes each amend twice: the
  # semantic <amend>, then <semx element="amend"> whose blocks carry the
  # computed labels. The semx is the form rendered.
  describe "presentation form" do
    let(:png) do
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=="
    end

    let(:xml) do
      minimal_iso_xml(<<~INNER)
        <bibdata type="standard"><ext><doctype>amendment</doctype></ext></bibdata>
        <sections>
          <clause id="c1"><title>Scope</title>
            <amend id="a1" change="modify">
              <description><p>Designate the existing NOTE as NOTE 1 and add the following new NOTE:</p></description>
              <newcontent><note number="2"><p>Semantic note body.</p></note></newcontent>
            </amend>
            <semx element="amend" source="a1">
              <p id="d1">Designate the existing NOTE as NOTE 1 and add the following new NOTE:</p>
              <quote type="newcontent">
                <note id="n2" autonum="2"><fmt-name><span class="fmt-caption-label"><span class="fmt-element-name">NOTE</span> <semx element="autonum" source="n2">2</semx></span><span class="fmt-label-delim"><tab/></span></fmt-name>
                  <p id="n2p">Presented note body.</p>
                </note>
              </quote>
            </semx>
          </clause>
          <clause id="c2"><title>Figures</title>
            <amend id="a2" change="modify">
              <description><p>Replace Figure A.1 with the following figure:</p></description>
            </amend>
            <semx element="amend" source="a2">
              <p id="d2">Replace Figure A.1 with the following figure:</p>
              <quote type="newcontent">
                <figure id="fig1" autonum="A.1"><fmt-name><span class="fmt-caption-label"><span class="fmt-element-name">Figure</span> <semx element="autonum" source="fig1">A.1</semx></span><span class="fmt-caption-delim"> — </span><semx element="name" source="nm1">Conical divider</semx></fmt-name>
                  <image src="data:image/png;base64,#{png}" mimetype="image/png" height="auto" width="auto"/>
                </figure>
              </quote>
            </semx>
          </clause>
          <clause id="c3"><title>Annex</title>
            <amend id="a3" change="add">
              <description><p>Add the following annex after Annex D.</p></description>
            </amend>
            <semx element="amend" source="a3">
              <p id="d3">Add the following annex after Annex D.</p>
              <quote id="ann" type="newcontent" obligation="normative" number="E">
                <p type="floating-title"><strong><span class="fmt-caption-label"><span class="fmt-element-name">Annex</span> <semx element="autonum" source="ann">E</semx></span></strong><br/><span class="fmt-obligation">(normative)</span><span class="fmt-caption-delim"><br/><br/></span><semx element="title" source="t1"><strong>Storage conditions</strong></semx></p>
                <p id="ap1">Containers of rice should be stored in covered premises.</p>
              </quote>
            </semx>
          </clause>
        </sections>
      INNER
    end

    # [[style, text], ...] for every body paragraph.
    let(:rendered) do
      convert_and_extract(adapter, xml) do |pkg|
        pkg.document.body.paragraphs.map do |p|
          [para_style_value(p), p.runs.map { |r| run_text(r) }.join]
        end
      end
    end
    let(:text) { rendered.map(&:last).join("\n") }

    def style_of(needle)
      rendered.find { |_, t| t.include?(needle) }&.first
    end

    def count_of(needle)
      rendered.count { |_, t| t.include?(needle) }
    end

    it "keeps the NOTE number and the figure label", :aggregate_failures do
      expect(text).to include("NOTE 2")
      expect(text).to include("Presented note body.")
      expect(text).to include("Figure A.1 — Conical divider")
    end

    it "keeps the added annex heading", :aggregate_failures do
      expect(text).to include("Annex E")
      expect(text).to include("(normative)")
      expect(text).to include("Storage conditions")
    end

    it "renders each amend once, from the presentation form", :aggregate_failures do
      expect(text).not_to include("Semantic note body.")
      expect(count_of("Designate the existing NOTE")).to eq(1)
      expect(count_of("Replace Figure A.1")).to eq(1)
    end

    it "styles both instructions and replacement paragraphs as body text", :aggregate_failures do
      expect(style_of("Add the following annex")).to eq("BodyText")
      expect(style_of("Containers of rice")).to eq("BodyText")
    end

    context "with the amend in an annex subclause" do
      let(:xml) do
        minimal_iso_xml(<<~INNER)
          <annex id="an" obligation="normative"><title>Annex</title>
            <clause id="ac"><title>Sub</title>
              <amend id="a9" change="modify">
                <description><p>Annex amend instruction.</p></description>
                <newcontent><note><p>Semantic annex note.</p></note></newcontent>
              </amend>
              <semx element="amend" source="a9">
                <p id="d9">Annex amend instruction.</p>
                <quote type="newcontent"><note id="n9" autonum="3"><fmt-name><span class="fmt-caption-label"><span class="fmt-element-name">NOTE</span> <semx element="autonum" source="n9">3</semx></span></fmt-name><p id="n9p">Presented annex note.</p></note></quote>
              </semx>
            </clause>
          </annex>
        INNER
      end

      it "renders the amend once, from the presentation form", :aggregate_failures do
        expect(count_of("Annex amend instruction.")).to eq(1)
        expect(text).to include("NOTE 3")
        expect(text).not_to include("Semantic annex note.")
      end
    end

    context "with the amend in an introduction subclause" do
      let(:xml) do
        minimal_iso_xml(<<~INNER)
          <preface><introduction id="i0"><title>Introduction</title>
            <clause id="ic"><title>Intro sub</title>
              <amend id="ai" change="modify">
                <description><p>INTRO-SEMANTIC instruction.</p></description>
                <newcontent><p>INTRO-SEMANTIC new.</p></newcontent>
              </amend>
              <semx element="amend" source="ai">
                <p id="aip">INTRO-PRES instruction.</p>
                <quote type="newcontent"><p id="ainp">INTRO-PRES new.</p></quote>
              </semx>
            </clause>
          </introduction></preface>
        INNER
      end

      it "renders the amend once, from the presentation form", :aggregate_failures do
        expect(text).not_to include("INTRO-SEMANTIC")
        expect(style_of("INTRO-PRES instruction.")).to eq("BodyText")
        expect(style_of("INTRO-PRES new.")).to eq("BodyText")
      end
    end

    context "with the amend in a bibliography clause" do
      let(:xml) do
        minimal_iso_xml(<<~INNER)
          <bibdata type="standard"><ext><doctype>amendment</doctype></ext></bibdata>
          <bibliography><clause id="bc"><title>BC</title>
            <amend id="BC" change="modify">
              <description><p>BC-SEM-desc</p></description>
              <newcontent><p>BC-SEM-new</p></newcontent>
            </amend>
            <semx element="amend" source="BC">
              <p id="BCp">BC-PRES-desc</p>
              <quote type="newcontent"><p id="BCq">BC-PRES-new</p></quote>
            </semx>
            <references id="r" normative="false"><title>R</title></references>
          </clause></bibliography>
        INNER
      end

      it "renders the amend once, from the presentation form", :aggregate_failures do
        expect(text).not_to include("BC-SEM")
        expect(count_of("BC-PRES-desc")).to eq(1)
        expect(count_of("BC-PRES-new")).to eq(1)
      end
    end

    context "with the amend in a colophon clause" do
      let(:xml) do
        minimal_iso_xml(<<~INNER)
          <colophon><clause id="cc"><title>CC</title>
            <amend id="CC" change="modify">
              <description><p>CC-SEM-desc</p></description>
              <newcontent><p>CC-SEM-new</p></newcontent>
            </amend>
            <semx element="amend" source="CC">
              <p id="CCp">CC-PRES-desc</p>
              <quote type="newcontent"><p id="CCq">CC-PRES-new</p></quote>
            </semx>
          </clause></colophon>
        INNER
      end

      it "renders the amend once, from the presentation form", :aggregate_failures do
        expect(text).not_to include("CC-SEM")
        expect(count_of("CC-PRES-desc")).to eq(1)
        expect(count_of("CC-PRES-new")).to eq(1)
      end
    end
  end
end
