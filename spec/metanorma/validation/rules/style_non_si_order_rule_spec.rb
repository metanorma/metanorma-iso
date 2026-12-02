require "spec_helper"

RSpec.describe Metanorma::Iso::Validation::Rules::StyleNonSiOrderRule do
  let(:state) { Metanorma::Iso::Validation::ConverterState.new(document: "spec") }
  let(:rule) { described_class.new }

  def context_with(body)
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="iso">
        <bibdata><docidentifier>ISO 1</docidentifier></bibdata>
        <sections>
          <clause id="c1"><title>One</title>
            #{body}
          </clause>
        </sections>
      </metanorma>
    XML
    root = Metanorma::IsoDocument::Root.from_xml(xml)
    Metanorma::Iso::Validation::Context.new(root: root, log: nil,
                                            state: state, shared: nil)
  end

  it "flags a parenthetical non-SI value with no preceding unit" do
    issues = rule.check(context_with(
      "<p>The measured pipeline length (3 miles) exceeds the design " \
      "limit.</p>"
    ))
    expect(issues.size).to eq(1)
    expect(issues.first.code).to eq("ISO_146")
    expect(issues.first.message).to include("(3 miles)")
    expect(issues.first.message).to include("SI value first")
  end

  it "flags a parenthetical knot value" do
    issues = rule.check(context_with(
      "<p>The wind speed (30 knots) was recorded at the station.</p>"
    ))
    expect(issues.size).to eq(1)
  end

  it "flags each offending parenthetical separately" do
    issues = rule.check(context_with(
      "<p>A length (3 miles) and a mass (5 lb) were recorded.</p>"
    ))
    expect(issues.size).to eq(2)
  end

  it "does not flag the SI-first shape" do
    expect(rule.check(context_with(
      "<p>The pipeline length is 5 km (3,5 miles).</p>"
    ))).to eq([])
  end

  it "does not flag a parenthetical preceded by any unit value" do
    expect(rule.check(context_with(
      "<p>The power output 450 hp (336 kW) is nominal.</p>"
    ))).to eq([])
  end

  it "does not flag an SI unit in the parenthetical" do
    expect(rule.check(context_with(
      "<p>A distance (5 km) separates the two sites.</p>"
    ))).to eq([])
  end

  it "does not flag citation callouts and cross-references" do
    expect(rule.check(context_with(
      "<p>See the requirements (3) and (4) and Table (see 5.2).</p>"
    ))).to eq([])
  end

  it "does not flag parentheticals whose content is not value+unit" do
    expect(rule.check(context_with(
      "<p>The results (see Table 3) are conclusive at 5 MPa.</p>"
    ))).to eq([])
  end

  it "judges the preceding text within its sentence" do
    expect(rule.check(context_with(
      "<p>Pressure was 5 MPa. The measured length (3 miles) exceeded the " \
      "limit.</p>"
    )).size).to eq(1)
  end

  describe "the SI / non-SI split (Unitsdb-sourced, metanorma-iso#1963)" do
    let(:unit_tokens) { Metanorma::Iso::Validation::UnitTokens }

    # The false positive the hand lists produced: °C was absent from
    # them, so a correct SI-first statement was flagged.
    it "does not flag an SI value followed by its Fahrenheit twin" do
      expect(rule.check(context_with(
        "<p>The oven is held at 25 °C (77 °F) for 2 h.</p>"
      ))).to eq([])
    end

    it "flags the Fahrenheit twin when no SI value precedes it" do
      issues = rule.check(context_with(
        "<p>The oven is held at room temperature (77 °F) for 2 h.</p>"
      ))
      expect(issues.size).to eq(1)
      expect(issues.first.message).to include("(77 °F)")
    end

    it "does not flag a parenthetical in a unit accepted for use with the SI" do
      ["(30 min)", "(5 L)", "(60 dB)", "(3 eV)", "(45 °)", "(3 t)"].each do |content|
        expect(rule.check(context_with("<p>The duration is fixed #{content}.</p>"))).to eq([]),
                                                                        "#{content} flagged"
      end
    end

    it "does not flag an SI value followed by a temporarily acceptable twin" do
      ["300 kPa (3 bar)", "15 m/s (30 kn)", "0,3 nm (3 Å)", "16 kPa (120 mmHg)"].each do |phrase|
        expect(rule.check(context_with("<p>The reading is #{phrase}.</p>"))).to eq([]),
                                                                       "#{phrase} flagged"
      end
    end

    it "flags a bare temporarily acceptable value" do
      ["(3 bar)", "(30 kn)", "(120 mmHg)", "(3 Å)"].each do |content|
        expect(rule.check(context_with("<p>The reading is #{content}.</p>")).size).to eq(1),
                                                                                    "#{content} passed"
      end
    end

    it "flags the registry's non-SI symbols, prefixed or plural" do
      ["(3 ft)", "(5 lb)", "(5 lbs)", "(90 psi)", "(3 gal)", "(7 hp)",
       "(3 kcal)", "(3 °R)", "(760 Torr)", "(1 atm)", "(60 mph)", "(3 in)",
       "(0,3 in)"].each do |content|
        expect(rule.check(context_with("<p>The value is #{content}.</p>")).size).to eq(1),
                                                                                 "#{content} passed"
      end
    end

    it "flags the registry's English unit names and their plurals" do
      ["(3 feet)", "(5 pounds)", "(3 inches)", "(60 miles per hour)",
       "(5 horsepower)", "(3 degrees Fahrenheit)", "(3 yards)"].each do |content|
        expect(rule.check(context_with("<p>The value is #{content}.</p>")).size).to eq(1),
                                                                                 "#{content} passed"
      end
    end

    it "does not flag information units, which have no SI equivalent" do
      ["(32 bit)", "(3 byte)"].each do |content|
        expect(rule.check(context_with("<p>The field is #{content} wide.</p>"))).to eq([])
      end
    end

    # Exhaustive: every flagged registry symbol reads as a value in a
    # parenthetical, and every SI symbol (with every prefix) and every
    # accepted symbol carries a primary value.
    it "matches every flagged registry symbol as a parenthetical value" do
      symbols = unit_tokens.non_si_symbols.grep_v(/\A[A-Za-z]\z/)
      missing = symbols.reject { |sym| described_class::VALUE_UNIT_REGEX.match?("5 #{sym}") }
      expect(missing).to eq([])
    end

    it "matches every flagged registry word form as a parenthetical value" do
      missing = unit_tokens.non_si_words.reject do |word|
        described_class::VALUE_UNIT_WORD_REGEX.match?("5 #{word}")
      end
      expect(missing).to eq([])
    end

    it "carries a primary value for every SI symbol under every prefix" do
      carrier = /\d\s*#{described_class::SI_CARRIER_PATTERN}/
      missing = unit_tokens.si_prefix_symbols.product(unit_tokens.si_symbols)
                             .map { |prefix, symbol| "5 #{prefix}#{symbol}" }
                             .reject { |value| value.match?(carrier) }
      expect(missing).to eq([])
    end

    it "carries a primary value for every accepted symbol" do
      carrier = /\d\s*(?:#{described_class::ACCEPTED_SYMBOL_PATTERN})(?![A-Za-z])/
      missing = unit_tokens.accepted_symbols.reject { |sym| "5 #{sym}".match?(carrier) }
      expect(missing).to eq([])
    end
  end
end
