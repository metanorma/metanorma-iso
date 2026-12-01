require "spec_helper"

RSpec.describe "Rules::Base exempt_doctypes DSL (metanorma-pdfa#130)" do
  let(:rules) { Metanorma::Iso::Validation::RuleRegistry.new.all }

  describe "DSL on Validation::Rules::Base" do
    before do
      stub_const("Metanorma::Iso::Validation::Rules::SpecExemptRule",
                 Class.new(Metanorma::Iso::Validation::Rules::Base) do
                   code "ISO_TEST"
                 end)
    end

    let(:rule_class) do
      Metanorma::Iso::Validation::Rules::SpecExemptRule
    end

    it "defaults to the empty list" do
      expect(rule_class.exempt_doctypes).to eq([])
    end

    it "defaults to a frozen list" do
      expect(rule_class.exempt_doctypes).to be_frozen
    end

    it "accumulates declarations across calls" do
      rule_class.exempt_doctypes "amendment"
      rule_class.exempt_doctypes "technical-corrigendum"

      expect(rule_class.exempt_doctypes)
        .to eq(%w[amendment technical-corrigendum])
    end

    it "returns a frozen accumulated list" do
      rule_class.exempt_doctypes "amendment"
      rule_class.exempt_doctypes "amendment"

      list = rule_class.exempt_doctypes
      expect(list).to be_frozen
      expect(list).to eq(["amendment"])
    end

    it "accepts multiple types in one call" do
      rule_class.exempt_doctypes "amendment", "technical-corrigendum"

      expect(rule_class.exempt_doctypes)
        .to eq(%w[amendment technical-corrigendum])
    end

    it "does not leak declarations to sibling or parent classes" do
      rule_class.exempt_doctypes "amendment"

      expect(Metanorma::Iso::Validation::Rules::Base.exempt_doctypes).to eq([])
      expect(Metanorma::Iso::Validation::Rules::StyleRule.exempt_doctypes)
        .to eq([])
    end
  end

  describe "audit: document-structure rules declare the amendment exemption" do
    # Owner-demanded mechanism: every rule whose policy category is
    # "Document structure" enforces (or pertains to) the full-standard
    # structure contract, which amendments and technical corrigenda do
    # not satisfy. A future structure rule without the declaration fails
    # here — either add the declaration, or reconsider whether the rule
    # really belongs to the "Document structure" category.
    let(:structure_rules) do
      rules.select do |rule|
        Array(rule.policy_metadata[:category])
          .include?("Document structure")
      end
    end

    it "discovers the document-structure rules" do
      expect(structure_rules).not_to be_empty
    end

    it "declares the amendment doctypes on every one of them" do
      missing = structure_rules.reject do |rule|
        %w[amendment technical-corrigendum]
          .all? { |doctype| rule.exempt_doctypes.include?(doctype) }
      end

      expect(missing.map(&:name)).to(
        eq([]),
        "Document structure rules without the amendment exemption " \
        "(declare `exempt_doctypes \"amendment\", " \
        "\"technical-corrigendum\"`): #{missing.map(&:name).join(', ')}",
      )
    end
  end
end
