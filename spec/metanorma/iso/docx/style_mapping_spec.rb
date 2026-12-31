# frozen_string_literal: true

require_relative "spec_helper"

RSpec.describe Metanorma::Iso::Docx::StyleMapping do
  subject(:mapping) { described_class.new }

  describe "#initialize" do
    it "loads the default DIS config" do
      expect(mapping.paragraph_styles).to be_a(Hash)
      expect(mapping.character_styles).to be_a(Hash)
      expect(mapping.numbering).to be_a(Hash)
    end

    it "raises on missing config file" do
      expect { described_class.new(config_path: "/nonexistent.yml") }.to raise_error(Errno::ENOENT)
    end
  end

  describe "#paragraph_style" do
    it "returns style for known keys" do
      expect(mapping.paragraph_style(:foreword)).to eq("ForewordTitle")
      expect(mapping.paragraph_style(:note)).to eq("Note")
      expect(mapping.paragraph_style(:example)).to eq("Example")
    end

    it "returns nil for unknown keys" do
      expect(mapping.paragraph_style(:nonexistent)).to be_nil
    end

    it "accepts string keys" do
      expect(mapping.paragraph_style("foreword")).to eq("ForewordTitle")
    end

    it "returns new template style IDs" do
      expect(mapping.paragraph_style(:figure_title)).to eq("Figuretitle")
      expect(mapping.paragraph_style(:table_title)).to eq("Tabletitle")
      expect(mapping.paragraph_style(:terms)).to eq("Terms")
      # Era C: TermsAdmitted is used for admitted/alt/deprecated (no
      # separate DeprecatedTerms styleId in DIS 15926).
      expect(mapping.paragraph_style(:admitted_term)).to eq("TermsAdmitted")
      expect(mapping.paragraph_style(:cover_large)).to eq("zzCoverlarge")
      expect(mapping.paragraph_style(:contents_title)).to eq("zzContents")
    end
  end

  describe "#character_style" do
    it "returns style for known keys" do
      expect(mapping.character_style(:hyperlink)).to eq("Hyperlink")
    end

    it "returns nil for unknown keys" do
      expect(mapping.character_style(:nonexistent)).to be_nil
    end
  end

  describe "#heading_style" do
    it "returns heading styleId for each level" do
      expect(mapping.heading_style(1)).to eq("Heading1")
      expect(mapping.heading_style(3)).to eq("Heading3")
      expect(mapping.heading_style(6)).to eq("Heading6")
    end

    it "returns nil for unmapped levels (strict — no fallback)" do
      expect(mapping.heading_style(7)).to be_nil
    end
  end

  describe "#annex_heading_style" do
    it "returns annex heading styles (a2–a6)" do
      expect(mapping.annex_heading_style(2)).to eq("a2")
      expect(mapping.annex_heading_style(3)).to eq("a3")
      expect(mapping.annex_heading_style(4)).to eq("a4")
    end

    it "maps level 1 explicitly to Heading1 (no resolver fallback)" do
      expect(mapping.annex_heading_style(1)).to eq("Heading1")
      expect(mapping.paragraph_style(:annex)).to eq("ANNEX")
    end
  end

  describe "#numbering_id" do
    it "returns numId for DIS numbering keys" do
      expect(mapping.numbering_id(:dash_list)).to eq(3)
      expect(mapping.numbering_id(:decimal_list)).to eq(1)
      expect(mapping.numbering_id(:body_clause)).to eq(4)
      expect(mapping.numbering_id(:annex_clause)).to eq(7)
      expect(mapping.numbering_id(:intro_clause)).to eq(8)
    end

    it "returns nil for unknown numbering keys" do
      expect(mapping.numbering_id(:nonexistent)).to be_nil
    end
  end
end

RSpec.describe Metanorma::Iso::Docx::StyleMapping, "#excluded?" do
  subject(:mapping) { described_class.new }

  {
    "8601 lowercase family" => "bibyear",
    "8601 author family" => "au1",
    "8601 CamelCase extra" => "AdmittedTerm",
    "Word builtin table" => "GridTable1Light",
    "locale pollution" => "Code-einrck",
    "Chinese Word numeric id" => "21103",
    "collaboration noise" => "Mention1",
  }.each do |category, style_id|
    it "excludes #{style_id} (#{category})" do
      expect(mapping.excluded?(style_id)).to be(true)
    end
  end

  it "does not exclude mapped Era C styles" do
    mapping.paragraph_styles.each_value do |style_id|
      expect(mapping.excluded?(style_id)).to be(false), style_id
    end
  end
end

RSpec.describe Metanorma::Iso::Docx::StyleMapping, "Simple template" do
  subject(:mapping) { described_class.new(template: :simple) }

  it "loads Simple template styles" do
    expect(mapping.paragraph_style(:note)).to eq("Note")
    expect(mapping.paragraph_style(:sourcecode)).to eq("Code")
  end

  it "uses Simple-specific figure/table title styles" do
    expect(mapping.paragraph_style(:figure_title_annex)).to eq("AnnexFigureTitle")
    expect(mapping.paragraph_style(:table_title_annex)).to eq("AnnexTableTitle")
  end

  it "uses Simple numbering definitions" do
    expect(mapping.numbering_id(:decimal_list)).to eq(1)
    expect(mapping.numbering_id(:annex_clause)).to eq(7)
    expect(mapping.numbering_id(:dash_list)).to eq(18)
  end

  it "falls back to BodyText for footnotes where Simple has no FootnoteText" do
    expect(mapping.paragraph_style(:footnote_text)).to eq("BodyText")
  end

  it "maps bibliography entries to ListParagraph, the accepted Simple output" do
    expect(mapping.paragraph_style(:biblio_entry)).to eq("ListParagraph")
  end
end

RSpec.describe Metanorma::Iso::Docx::StyleMapping, "Simple run styles (P2-003)" do
  subject(:mapping) { described_class.new(template: :simple) }

  let(:library) { Metanorma::Iso::Docx::StyleLibrary.load_default(template: :simple) }

  it "maps Hyperlink to a character style the Simple template defines" do
    expect(mapping.character_style(:hyperlink)).to eq("Hyperlink")
    expect(library.character_style?("Hyperlink")).to be(true)
  end

  it "maps every Simple character style to one the template defines" do
    mapping.character_styles.each_value do |style_id|
      expect(library.character_style?(style_id)).to be(true)
    end
  end

  # The card's other rStyles are not character styles in the Simple
  # template, so emitting them as rStyle would reference a style that
  # is missing or of the wrong type.
  %w[zzCover normref FootnoteReference EndnoteReference rptBold rptItalic].each do |id|
    it "has no #{id} style, so no run style is mapped for it" do
      expect(library.style?(id)).to be(false)
    end
  end

  %w[a2 a3 ForewordText Source].each do |id|
    it "defines #{id} as a paragraph style only, not a run style" do
      expect(library.paragraph_style?(id)).to be(true)
      expect(library.character_style?(id)).to be(false)
    end
  end

  it "leaves footnote and stem run styles unmapped in Simple" do
    expect(mapping.character_style(:footnote_reference)).to be_nil
    expect(mapping.character_style(:stem)).to be_nil
  end
end

RSpec.describe Metanorma::Iso::Docx::Templates do
  describe ".template_path" do
    it "returns DIS template path" do
      expect(Metanorma::Iso::Docx::Templates.template_path(:dis))
        .to end_with("data/iso-dis/template.docx")
    end

    it "returns Simple template path" do
      expect(Metanorma::Iso::Docx::Templates.template_path(:simple))
        .to end_with("data/iso-simple/template.dotx")
    end

    it "defaults to DIS for unknown types" do
      expect(Metanorma::Iso::Docx::Templates.template_path(:unknown))
        .to end_with("data/iso-dis/template.docx")
    end
  end

  describe ".style_mapping_path" do
    it "returns DIS mapping path" do
      expect(Metanorma::Iso::Docx::Templates.style_mapping_path(:dis))
        .to end_with("data/iso-dis/style_mapping.yml")
    end

    it "returns Simple mapping path" do
      expect(Metanorma::Iso::Docx::Templates.style_mapping_path(:simple))
        .to end_with("data/iso-simple/style_mapping.yml")
    end
  end
end

RSpec.describe Metanorma::Iso::Docx, ".default_docx_template" do
  it "returns a path to the bundled DIS template" do
    path = Metanorma::Iso::Docx.default_docx_template
    expect(path).to end_with("data/iso-dis/template.docx")
    expect(File.exist?(path)).to be(true)
  end
end
