require "spec_helper"

RSpec.describe Metanorma::Iso::Validation::Rules::StyleVerbalFormsRule do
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

  it "flags requirement-shaped 'will be'" do
    issues = rule.check(context_with("the device will be tested"))
    expect(issues.size).to eq(1)
    expect(issues.first.code).to eq("ISO_118")
    expect(issues.first.message).to include("shall")
  end

  it "flags the closed-list continuations of 'will'" do
    ["will apply to all units", "will contain a label",
     "will consist of three parts", "will not be reused"].each do |text|
      issues = rule.check(context_with("the device #{text}"))
      expect(issues.size).to eq(1), "expected '#{text}' to be flagged"
    end
  end

  it "suggests shall in the message" do
    issues = rule.check(context_with("the mixture will consist of water"))
    expect(issues.first.message).to include("'will consist'")
  end

  it "does not flag 'shall'" do
    expect(rule.check(context_with(
      "the device shall be tested"
    ))).to eq([])
  end

  # metanorma-iso#1963: the closed continuation list let "will address"
  # pass while the policy bans "will" wholesale; future-tense narration is
  # now reported too, as the rule's comment always stated.
  it "flags future-tense 'will' narration as a warning" do
    issues = rule.check(context_with(
      "the next edition will address this topic"
    ))
    expect(issues.size).to eq(1)
    expect(issues.first.message).to include("'will address'")
  end

  it "does not flag the noun 'will'" do
    expect(rule.check(context_with(
      "the will of the parties governs"
    ))).to eq([])
  end

  describe "auxiliary 'will' (derived, metanorma-iso#1963)" do
    # The four-verb list let these pass silently.
    it "flags every verbal continuation of 'will'" do
      ["will meet the requirement", "will provide the data", "will result in failure",
       "will comply with Annex A", "will not be permitted", "will apply to all sizes",
       "will contain the reagent", "will be tested"].each do |phrase|
        issues = rule.check(context_with("The system #{phrase}."))
        expect(issues.size).to eq(1), "'#{phrase}' not flagged"
        expect(issues.first.code).to eq("ISO_118")
      end
    end

    it "does not flag the noun 'will' behind a determiner or possessive" do
      ["the will of the committee", "their will to succeed", "a will to change",
        "free will", "good will", "its own will", "this will to act"].each do |phrase|
        expect(rule.check(context_with("The #{phrase} prevails."))).to eq([]), "'#{phrase}' flagged"
      end
    end

    it "does not flag 'will' inside a word" do
      ["willing", "willpower", "goodwill", "unwilling"].each do |word|
        expect(rule.check(context_with("The #{word} of the team."))).to eq([]), "#{word} flagged"
      end
    end
  end
end
