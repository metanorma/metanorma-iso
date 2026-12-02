require "spec_helper"

RSpec.describe Metanorma::Iso::Validation::Rules::StyleAssureEnsureRule do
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

  it "flags 'assure that' clauses" do
    %w[assure assures assured].each do |verb|
      issues = rule.check(context_with(
        "The checks #{verb} that the measurement is traceable."
      ))
      expect(issues.size).to eq(1), "expected '#{verb} that' flagged"
      expect(issues.first.code).to eq("ISO_71")
      expect(issues.first.message).to include("ensure")
    end
  end

  it "flags 'assure' with an inanimate article object" do
    issues = rule.check(context_with(
      "The procedures assure the integrity of the data."
    ))
    expect(issues.size).to eq(1)
    expect(issues.first.message).to include("ensure")
  end

  it "flags 'assured' with data and quality nouns" do
    %w[data quality accuracy results performance values].each do |noun|
      issues = rule.check(context_with("The method has assured #{noun}."))
      expect(issues.size).to eq(1), "expected 'assured #{noun}' flagged"
    end
  end

  it "passes 'assure' with a personal object" do
    %w[user users reader customer operator public].each do |person|
      expect(rule.check(context_with(
        "The instructions assure the #{person} of safe operation."
      ))).to eq([]), "expected 'assure the #{person}' to pass"
    end
  end

  it "passes 'ensure' usage" do
    expect(rule.check(context_with(
      "The checks ensure that the measurement is traceable. " \
      "The procedures ensure the integrity of the data."
    ))).to eq([])
  end

  describe "person reference (derived, metanorma-iso#1963)" do
    # The false positives the hand PERSON_WORDS produced: every agent
    # noun outside the 45 listed words read as a thing.
    it "passes the agent nouns the hand list never carried" do
      %w[investigator engineer technician scientist specialist librarian
         physician assistant applicant participant employee trainee nominee
         referee volunteer entrepreneur chairman spokeswoman
         manufacturer installer purchaser subscriber examiner inspector
         operator tester auditor assessor evaluator coordinator designer
         developer producer distributor reseller licensor licensee
         delegate candidate representative executive authority party
         pilot victim witness member consumer].each do |noun|
        expect(rule.check(context_with(
          "The board assures the #{noun} that the result stands."
        ))).to eq([]), "'assure the #{noun}' flagged"
      end
    end

    # Exhaustive over the agentive suffix table: a wug-stem plus every
    # productive suffix is a person reference.
    it "passes any noun carrying an agentive suffix" do
      %w[er or ist ian ant ent ee eer eur man woman person].each do |suffix|
        expect(rule.check(context_with(
          "The board assures the wug#{suffix} of continued support."
        ))).to eq([]), "'wug#{suffix}' flagged"
      end
    end

    it "passes a person head behind one adjectival modifier" do
      ["assure the investigating officer", "assure the responsible authority",
       "assure the qualified technician", "assure the affected user",
       "assure the national regulator"].each do |phrase|
        expect(rule.check(context_with("The procedures #{phrase} of safety."))).to eq([]),
                                                                     "#{phrase} flagged"
      end
    end

    it "flags things, including suffixed non-persons and -ment nominals" do
      %w[integrity data quality system procedure document equipment
         requirement agreement measurement commitment process success
         business guarantee settee wugment].each do |noun|
        expect(rule.check(context_with(
          "The procedures assure the #{noun} of the data."
        )).size).to eq(1), "'assure the #{noun}' passed"
      end
    end

    it "flags a modifier followed by a thing" do
      ["assure the operating temperature", "assure the documented procedure",
       "assure the final report"].each do |phrase|
        expect(rule.check(context_with("The system must #{phrase}.")).size).to eq(1),
                                                                    "#{phrase} passed"
      end
    end

    it "names the whole object in its message" do
      issues = rule.check(context_with("The procedures assure the operating temperature."))
      expect(issues.first.message).to include("assure the operating temperature")
    end
  end
end
