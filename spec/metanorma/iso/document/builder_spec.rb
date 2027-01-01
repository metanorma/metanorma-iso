# frozen_string_literal: true

require "spec_helper"
require "metanorma"

RSpec.describe Metanorma::Iso::Document::Builder do
  let(:attributes) do
    {
      "docnumber" => "99999",
      "title-main-en" => "Guidelines for addressing climate change in standards",
      "doctype" => "guide",
      "docstage" => "50",
      "docsubstage" => "60",
      "iteration" => "2",
      "copyright-year" => "2020",
      "language" => "en",
      "technical-committee" => "Technical Management Board - groups",
      "technical-committee-type" => "TC",
      "secretariat" => "SAC",
      "library-ics" => "01.120",
      "mn-document-class" => "iso",
    }
  end

  let(:node) { Metanorma::Document::Builder::Attributes.new(attributes) }
  let(:converter) { Metanorma::Document::Builder::FlavorConverter.for(:iso, node) }
  let(:bibdata) { described_class::Bibdata.build(node, converter: converter) }

  it "builds the ISO bibliographic record as a Relaton ISO item" do
    expect(bibdata).to be_a(Relaton::Iso::ItemData)
    expect(bibdata.title.map(&:type)).to eq(["main", "title-main"])
    expect(bibdata.title.map(&:content)).to eq(
      ["Guidelines for addressing climate change in standards"] * 2,
    )
    expect(bibdata.schema_version).to be_nil
  end

  it "renders every document identifier from the Pubid identifier" do
    identifiers = bibdata.docidentifier.to_h { |d| [d.type, d.content] }
    expect(identifiers.keys).to eq(
      %w(ISO iso-reference URN iso-undated iso-with-lang),
    )
    expect(identifiers["ISO"]).to eq("ISO FDGuide 99999.2:2020")
    expect(identifiers["URN"]).to eq("urn:iso:std:iso:guide:99999:stage-50.00.v2:en")
    expect(identifiers["iso-undated"]).to eq("ISO FDGuide 99999.2")
    expect(identifiers["iso-with-lang"]).to eq("ISO FDGuide 99999.2:2020(en)")
    expect(bibdata.docidentifier.find(&:primary).type).to eq("ISO")
    expect(bibdata.docnumber).to eq("99999")
  end

  it "states the stage, substage and iteration" do
    expect(bibdata.status.stage.content).to eq("50")
    expect(bibdata.status.stage.abbreviation).to eq("FDGUIDE")
    expect(bibdata.status.substage.content).to eq("60")
    expect(bibdata.status.iteration).to eq("2")
  end

  it "names the author, committees, agency, secretariat and publisher" do
    roles = bibdata.contributor.map do |contributor|
      role = contributor.role.first
      [role.type, role.description.map(&:content).first]
    end
    expect(roles).to eq([
      ["author", nil], ["author", "committee"], ["authorizer", "Agency"],
      ["author", "secretariat"], ["publisher", nil], ["authorizer", "committee"],
    ])
    publisher = bibdata.contributor.find { |c| c.role.first.type == "publisher" }
    expect(publisher.organization.name.first.content)
      .to eq("International Organization for Standardization")
    expect(publisher.organization.abbreviation.content).to eq("ISO")
    committee = bibdata.contributor.find { |c| c.role.first.description.any? }
    expect(committee.organization.subdivision.first.type).to eq("Technical committee")
    expect(committee.organization.subdivision.first.subtype).to eq("TC")
    expect(committee.organization.subdivision.first.name.first.content)
      .to eq("Technical Management Board - groups")
  end

  it "carries the copyright, language and script" do
    expect(bibdata.copyright.first.from).to eq("2020")
    expect(bibdata.copyright.first.owner.first.organization.abbreviation.content)
      .to eq("ISO")
    expect(bibdata.language).to eq(["en"])
    expect(bibdata.script).to eq(["Latn"])
  end

  it "carries the ISO extension" do
    expect(bibdata.ext.doctype.content).to eq("guide")
    expect(bibdata.ext.flavor).to eq("iso")
    expect(bibdata.ext.stagename.content).to eq("Final Draft Guide")
    expect(bibdata.ext.stagename.abbreviation).to eq("FDGUIDE")
    expect(bibdata.ext.ics.map(&:code)).to eq(["01.120"])
    expect(bibdata.ext.structuredidentifier.project_number.content).to eq("ISO 99999")
  end

  it "is the document model's bibdata, serialized by the document" do
    root = Metanorma::Iso::Document::Root.new(bibdata: bibdata)
    expect(root.bibdata).to be_a(Relaton::Iso::ItemData)
    expect(root.to_xml).to include(
      '<docidentifier type="ISO" primary="true">ISO FDGuide 99999.2:2020</docidentifier>',
      '<stage abbreviation="FDGUIDE">50</stage>',
    )
  end

  it "renders an amendment-family identifier against its base document" do
    attrs = {
      "docnumber" => "17301", "partnumber" => "1",
      "amendment-number" => "1", "updates" => "ISO 17301-1:2023",
      "doctype" => "amendment", "docstage" => "60",
      "docsubstage" => "60", "copyright-year" => "2023",
      "language" => "en", "mn-document-class" => "iso",
    }
    node = Metanorma::Document::Builder::Attributes.new(attrs)
    converter = Metanorma::Document::Builder::FlavorConverter.for(:iso, node)
    identifiers = described_class::Bibdata.build(node, converter: converter)
      .docidentifier.to_h { |d| [d.type, d.content] }
    expect(identifiers).to eq(
      "ISO" => "ISO 17301-1:2023/Amd 1:2023",
      "iso-reference" => "ISO 17301-1:2023/Amd 1:2023(E)",
      "URN" => "urn:iso:std:iso:17301:-1:ed-1:amd:1:2023:v1:en",
    )
  end

  it "defaults a committee subdivision subtype to its committee code" do
    attrs = attributes.except("technical-committee-type")
    node = Metanorma::Document::Builder::Attributes.new(attrs)
    converter = Metanorma::Document::Builder::FlavorConverter.for(:iso, node)
    committee = described_class::Bibdata.build(node, converter: converter)
      .contributor.find { |c| c.role.first.description.any? }
    subdivision = committee.organization.subdivision.first
    expect(subdivision.type).to eq("Technical committee")
    expect(subdivision.subtype).to eq("TC")
  end

  describe "nested section structure" do
    def build_root(source)
      core = Metanorma::Document::Builder::Source.parse(source)
      node = Metanorma::Document::Builder::Attributes.from_document(
        core, backend: "iso",
      )
      converter = Metanorma::Document::Builder::FlavorConverter.for("iso", node)
      Metanorma::Document::Builder.build(
        core, root_class: Metanorma::Iso::Document::Root,
              converter: converter, node: node,
      )
    end

    it "nests definitions subclauses as definitions sections" do
      root = build_root(<<~ADOC)
        = Test document

        :docnumber: 99999
        :language: en
        :mn-document-class: iso
        :title-main-en: Test document

        == Scope

        Text.

        == Symbols and Abbreviations

        === Operators

        Ops.

        === Symbols

        Symbols.

        === Abbreviations

        Abbrevs.
      ADOC
      definitions = root.sections.definitions
      expect(definitions.definitions.map do |section|
        [section.title.text.join, section.type]
      end).to eq([
        ["Operators", nil],
        ["Symbols", "symbols"],
        ["Abbreviations", "abbreviated_terms"],
      ])
    end

    it "keeps an appendix-styled nested subsection as a clause" do
      root = build_root(<<~ADOC)
        = Test document

        :docnumber: 99999
        :language: en
        :mn-document-class: iso
        :title-main-en: Test document

        == Clause

        === Subsection

        Text.

        [appendix]
        === Marked subsection

        More text.
      ADOC
      clause = root.sections.clause.find { |c| c.title.text.join == "Clause" }
      expect(clause.clause.map { |c| c.title.text.join })
        .to eq(["Subsection", "Marked subsection"])
      expect(root.annex).to be_empty
    end
  end

  describe "bibliography prefetch" do
    it "prefetches all bibliography entries before resolving them" do
      events = []
      bibliography_class =
        Class.new(Metanorma::Document::Builder::Bibliography) do
          define_method(:prefetch) do |entries|
            events << [:prefetch, Array(entries).map(&:anchor_name)]
            super(entries)
          end

          define_method(:resolve) do |entry|
            events << [:resolve, entry.anchor_name]
            super(entry)
          end
        end

      core = Metanorma::Document::Builder::Source.parse(<<~ADOC)
        = Test document

        :docnumber: 99999
        :language: en
        :mn-document-class: iso
        :title-main-en: Test document
        :no-isobib:

        == Scope

        Text.

        [bibliography]
        == Bibliography

        * [[[ref_a,ISO 1:2020]]], Reference one
        * [[[ref_b,ISO 2:2020]]], Reference two
      ADOC
      node = Metanorma::Document::Builder::Attributes.from_document(
        core, backend: "iso",
      )
      converter = Metanorma::Document::Builder::FlavorConverter.for("iso", node)
      builder = Class.new(described_class) do
        attr_writer :bibliography
      end.new(Metanorma::Iso::Document::Root, converter: converter, node: node)
      builder.bibliography = bibliography_class.new(converter, node)
      root = builder.build(core)

      expect(events.first).to eq([:prefetch, %w(ref_a ref_b)])
      expect(events.drop(1).map(&:first).uniq).to eq([:resolve])
      expect(root.bibliography.references.first.references.map(&:anchor))
        .to contain_exactly("ref_a", "ref_b")
    end
  end
end
