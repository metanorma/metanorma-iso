require "spec_helper"

RSpec.describe Metanorma::Iso::Validation::Rules::StyleOrdinalsRule do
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

  it "flags firstly, secondly and thirdly" do
    issues = rule.check(context_with(
      "firstly measure, secondly record, thirdly report"
    ))
    expect(issues.size).to eq(3)
    expect(issues.first.code).to eq("ISO_106")
    expect(issues.first.message)
      .to include("use 'first', 'second', 'third'")
  end

  it "passes for ordinal adjectives" do
    expect(rule.check(context_with(
      "the first step is the second attempt"
    ))).to eq([])
  end

  describe "ordinal adverbs (derived, metanorma-iso#1963)" do
    it "flags every ordinal word with 'ly'" do
      described_class::ORDINAL_WORDS.each do |word|
        issues = rule.check(context_with("The samples are sorted #{word}ly by mass."))
        expect(issues.size).to eq(1), "'#{word}ly' not flagged"
        expect(issues.first.message).to include("'#{word}ly'")
      end
    end

    it "flags the hyphenated compound ordinal adverbs" do
      described_class::ORDINAL_TENS.each do |ten|
        issues = rule.check(context_with("The list runs #{ten}-firstly to the end."))
        expect(issues.size).to eq(1), "'#{ten}-firstly' not flagged"
      end
    end

    it "does not flag ordinals used as adjectives or non-ordinal -ly words" do
      ["the first principle", "the twenty-first sample", "a friendly tone",
       "a justly earned result", "a monthly meeting", "fortnightly reviews"].each do |phrase|
        expect(rule.check(context_with(phrase.capitalize))).to eq([]), "#{phrase} flagged"
      end
    end
  end
end
