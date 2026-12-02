require "spec_helper"

RSpec.describe Metanorma::Iso::Validation::Rules::StyleWordsDigitsRule do
  let(:state) { Metanorma::Iso::Validation::ConverterState.new(document: "spec") }
  let(:rule) { described_class.new }

  def context_with(text)
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="iso">
        <bibdata><docidentifier>ISO 1</docidentifier></bibdata>
        <sections>
          <clause id="c1"><title>One</title>
            <p>#{text}</p>
          </clause>
        </sections>
      </metanorma>
    XML
    root = Metanorma::IsoDocument::Root.from_xml(xml)
    Metanorma::Iso::Validation::Context.new(root: root, log: nil,
                                            state: state, shared: nil)
  end

  it "flags standalone digits one to nine in prose" do
    issues = rule.check(context_with("The batch has 3 samples."))
    expect(issues.size).to eq(1)
    expect(issues.first.code).to eq("ISO_121")
    expect(issues.first.message).to include("'3'")
    expect(issues.first.message).to include("words")
  end

  it "flags the brief's 'two of the 4 tests' case" do
    issues = rule.check(context_with("Two of the 4 tests failed."))
    expect(issues.size).to eq(1)
    expect(issues.first.message).to include("'4'")
  end

  it "flags each distinct digit once" do
    issues = rule.check(context_with("Use 2 plates and 5 covers."))
    expect(issues.size).to eq(2)
  end

  it "exempts digits with unit tokens" do
    expect(rule.check(context_with(
      "The sample is 3 mm thick, the run lasts 5 min, the load is 2 N " \
      "and the gap is 4mm wide."
    ))).to eq([])
  end

  it "exempts digits with spelled time quantities" do
    expect(rule.check(context_with(
      "The process takes 3 days, 2 hours and 5 weeks in total."
    ))).to eq([])
  end

  it "exempts digits in percent contexts" do
    expect(rule.check(context_with(
      "The fraction is 5 %, the share is 3 percent and the rest is 2 %."
    ))).to eq([])
  end

  it "exempts digits in comparisons and ranges" do
    expect(rule.check(context_with(
      "The committee counted 8 votes to 6, the ratio is 3 to 5 and the " \
      "range covers 4 to 7. Values from 2-5 apply."
    ))).to eq([])
  end

  it "exempts digits after reference tokens" do
    expect(rule.check(context_with(
      "See Clause 3, Table 4, Figure 5 and annex 6. Consult ISO 8 and " \
      "IEC 2 for details."
    ))).to eq([])
  end

  it "exempts letter-digit designations and part suffixes" do
    expect(rule.check(context_with(
      "Use M3 screws on an A4 sheet per part 2 of ISO 10303-1."
    ))).to eq([])
  end

  it "exempts dates and multi-digit numbers" do
    expect(rule.check(context_with(
      "The method dates from 3 January 2020; 12 samples were tested on " \
      "5 June."
    ))).to eq([])
  end

  it "exempts decimals and thousands separators" do
    expect(rule.check(context_with(
      "The thickness is 3.5 mm and the batch has 1,000 items."
    ))).to eq([])
  end

  it "exempts currency contexts" do
    expect(rule.check(context_with(
      "The fee is $3 per item, capped at 5 euros."
    ))).to eq([])
  end

  it "exempts sentence-start digits (StyleSentenceStartNumberRule's scope)" do
    expect(rule.check(context_with(
      "3 samples were tested today."
    ))).to eq([])
  end

  it "passes prose with numbers as words" do
    expect(rule.check(context_with(
      "The batch has three samples and four covers."
    ))).to eq([])
  end

  it "does not flag digits inside larger numbers or codes" do
    expect(rule.check(context_with(
      "Follow ISO 80000-1: use tolerance class 10 and grade 15."
    ))).to eq([])
  end

  describe "unit licensing (Unitsdb-derived, metanorma-iso#1963)" do
    let(:unit_tokens) { Metanorma::Iso::Validation::UnitTokens }

    # Exhaustive: every printable symbol the registry records is a token.
    it "licenses every Unitsdb unit symbol" do
      tokens = unit_tokens.all_symbols - described_class::ENGLISH_HOMOGRAPH_UNITS
      missing = tokens.reject { |token| described_class::UNIT_FOLLOW_REGEX.match?(token) }
      expect(missing).to eq([])
    end

    # Exhaustive: the Brochure's prefix composition, every prefix on
    # every SI symbol.
    it "licenses every SI prefix on every SI symbol" do
      # Atto + siemens/tesla spell the homographs "as"/"at"; the rule
      # keeps them out, case-insensitively, with the English words.
      homographs = described_class::ENGLISH_HOMOGRAPH_UNITS
      missing = unit_tokens.si_prefix_symbols.product(unit_tokens.si_symbols)
                             .map { |prefix, symbol| "#{prefix}#{symbol}" }
                             .reject { |token| homographs.any? { |word| token.casecmp?(word) } }
                             .reject { |token| described_class::UNIT_FOLLOW_REGEX.match?(token) }
      expect(missing).to eq([])
    end

    it "never licenses the English homographs, prefixed or not" do
      described_class::ENGLISH_HOMOGRAPH_UNITS.each do |word|
        expect(described_class::UNIT_FOLLOW_REGEX.match?(word)).to be(false), "#{word} licensed"
        expect(rule.check(context_with("Divided into 3 #{word} shown here.")).size).to eq(1)
      end
    end

    # The false positives the hand list produced: "3 MW" and "5 kV"
    # were flagged as style errors.
    it "exempts the units the hand list missed" do
      %w[MW GW kW kV mV dB lm lx cd kWh MPa kJ kN MN µg μm GHz THz
         mol var Bq Gy Sv kat Ω Ohm ft yd mph bar kn].each do |unit|
        expect(rule.check(context_with("The reading is 3 #{unit}."))).to eq([]), "3 #{unit} flagged"
      end
    end

    it "exempts multi-digit quantities whatever the unit" do
      expect(rule.check(context_with("The temperature is 300 K and 25 °C."))).to eq([])
    end

    it "still flags a digit before a non-unit word" do
      ["3 Widgets", "3 pages", "3 samples", "3 persons", "3 parts", "3 CDs",
       "3 molten samples", "3 kettles", "3 large kettles"].each do |phrase|
        expect(rule.check(context_with("The batch has #{phrase}.")).size).to eq(1), "#{phrase} passed"
      end
    end
  end
end
