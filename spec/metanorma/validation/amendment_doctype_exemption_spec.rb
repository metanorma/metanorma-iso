require "spec_helper"

RSpec.describe "amendment doctype exemption in ModelValidator (metanorma-pdfa#130)" do
  # The full-standard structure contract rules: section sequencing
  # (ISO_28), Scope presence (ISO_29), Normative references presence
  # (ISO_30), Terms presence (ISO_31), Scope subclauses (ISO_39).
  STRUCTURE_CODES = %w[ISO_28 ISO_29 ISO_30 ISO_31 ISO_39].freeze

  let(:amendment_state) do
    Metanorma::Iso::Validation::ConverterState.new(
      lang: "en", script: "Latn", doctype: "amendment", document: "spec",
    )
  end

  let(:standard_state) do
    Metanorma::Iso::Validation::ConverterState.new(
      lang: "en", script: "Latn", doctype: "international-standard",
      document: "spec"
    )
  end
  # Minimal document without a Scope clause and without terms: the
  # presence rules fire against an International Standard.
  let(:minimal_xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="iso">
        <bibdata><docidentifier>ISO 1</docidentifier></bibdata>
        <sections/>
      </metanorma>
    XML
  end
  # A document whose sequencing and scope-subclause violations fire:
  # Foreword followed by a plain clause, a Scope with a subclause, and a
  # non-normative references section.
  let(:sequencing_xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="iso">
        <bibdata><docidentifier>ISO 1</docidentifier></bibdata>
        <preface><foreword id="fw"><p>Foreword</p></foreword></preface>
        <sections>
          <clause id="c1"><title>Other</title><p>Text</p></clause>
          <clause type="scope" id="scope"><title>Scope</title>
            <clause id="sub"><title>Sub</title></clause>
          </clause>
        </sections>
        <bibliography>
          <references normative="false"><title>Bibliography</title></references>
        </bibliography>
      </metanorma>
    XML
  end

  def codes_for(state, xml)
    Metanorma::Iso::Validation::ModelValidator
      .run(xml, log: nil, state: state).issues.map(&:code)
  end

  context "with an amendment-doctype document" do
    it "skips ISO_29 and ISO_31 on the minimal document" do
      expect(codes_for(amendment_state, minimal_xml) & STRUCTURE_CODES)
        .to be_empty
    end

    it "skips ISO_28, ISO_30 and ISO_39 on the sequencing document" do
      expect(codes_for(amendment_state, sequencing_xml) & STRUCTURE_CODES)
        .to be_empty
    end
  end

  context "with an international-standard document" do
    it "still fires the presence rules on the minimal document" do
      codes = codes_for(standard_state, minimal_xml)
      expect(codes).to include("ISO_29", "ISO_31")
    end

    it "still fires the sequencing rules on the sequencing document" do
      codes = codes_for(standard_state, sequencing_xml)
      expect(codes).to include("ISO_28", "ISO_30", "ISO_39")
    end
  end
end
