require "spec_helper"

RSpec.describe Metanorma::Iso::Validation::Rules::StyleAbbrevArticlesRule do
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

  # Spec-side mirror of the letter-name pronunciation table: the
  # correct article for a letter-wise initialism follows the SOUND of
  # the first letter's name (metanorma-pdfa#131, #132).
  LETTER_ARTICLE = {
    "A" => "an", "B" => "a", "C" => "a", "D" => "a", "E" => "an",
    "F" => "an", "G" => "a", "H" => "an", "I" => "an", "J" => "a",
    "K" => "a", "L" => "an", "M" => "an", "N" => "an", "O" => "an",
    "P" => "a", "Q" => "a", "R" => "an", "S" => "an", "T" => "a",
    "U" => "a", "V" => "a", "W" => "a", "X" => "an", "Y" => "a",
    "Z" => "a",
  }.freeze

  it "has a complete 26-letter pronunciation table consistent with the sounds" do
    expect(described_class::FIRST_LETTER_VOWEL_SOUND.keys.sort)
      .to eq([*"A".."Z"])
    LETTER_ARTICLE.each do |letter, article|
      rule_article = described_class::FIRST_LETTER_VOWEL_SOUND[letter] ? "an" : "a"
      expect(rule_article).to eq(article),
        "rule table disagrees with the pronunciation table for #{letter}"
    end
  end

  # Table-driven, one example per letter: the correct article is
  # accepted, the wrong one is flagged.
  LETTER_ARTICLE.each do |letter, article|
    initialism = "#{letter}XP" # synthetic two-plus-capital token
    wrong_article = article == "an" ? "a" : "an"

    it "flags '#{wrong_article} #{initialism}' and accepts " \
       "'#{article} #{initialism}' (#{letter}-initial, #{article})" do
      wrong = rule.check(context_with(
        "uses #{wrong_article} #{initialism} reference"
      ))
      expect(wrong.size).to eq(1), "expected '#{wrong_article} #{initialism}' " \
                                   "to be flagged as #{article}"
      expect(wrong.first.code).to eq("ISO_63")
      expect(wrong.first.message).to include("use '#{article}'")

      expect(rule.check(context_with(
        "uses #{article} #{initialism} reference"
      ))).to(eq([]), "expected '#{article} #{initialism}' to be accepted")
    end
  end

  it "accepts the correct article for real initialisms (metanorma-pdfa#132)" do
    # U ("you") is a consonant sound: "a URL" is correct, and so are
    # "a UN", "a URN", "a UML"; G ("gee") and P ("pee"), J ("jay") are
    # consonants; H ("aitch"), X ("ex"), F ("ef") are vowel sounds.
    text = "a URL, a UN resolution, a URN, a UML model, a GPS receiver, " \
           "a PDF form, a JPG image, an HTTP request, an XML file, " \
           "an FPGA board, an ISO standard"
    expect(rule.check(context_with(text))).to eq([])
  end

  it "flags the wrong article for real initialisms in either direction" do
    issues = rule.check(context_with(
      "uses an URL, a XML file, a HTTP request, a FPGA board, " \
      "a ISO standard and a PDF"
    ))
    # wrong: an URL, a XML, a HTTP, a FPGA, a ISO; right: a PDF
    expect(issues.size).to eq(5)
    expect(issues.map(&:code).uniq).to eq(["ISO_63"])
  end

  it "flags 'a ISO' and 'a XML' specifically (issue metanorma-pdfa#131 regression guard)" do
    issues = rule.check(context_with("a ISO standard and a XML file"))
    expect(issues.size).to eq(2)
    expect(issues.map(&:code).uniq).to eq(["ISO_63"])
  end

  it "flags sentence-initial 'A' before vowel-sound initialisms" do
    issues = rule.check(context_with("A XML file is provided."))
    expect(issues.size).to eq(1)
    expect(issues.first.message).to include("use 'an'")
  end

  it "does not flag word-pronounced acronyms (initialism-vs-word distinction)" do
    # Acronyms read as words take the word's article; the letter-wise
    # table is out of scope for them, in either direction.
    text = "a RAM chip, a NATO body, a LAN cable, a NASA mission, " \
           "a SARS study, a SAP system, a SCADA network, an SAP module"
    expect(rule.check(context_with(text))).to eq([])
  end

  it "does not flag 'an' before vowel-sound-letter initialisms" do
    text = "an XML file, an SQL database, and an ISO standard"
    expect(rule.check(context_with(text))).to eq([])
  end

  it "does not flag lowercase spellings" do
    expect(rule.check(context_with(
      "a gps receiver is used"
    ))).to eq([])
  end
end
