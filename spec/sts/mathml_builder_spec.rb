# frozen_string_literal: true

require_relative "spec_helper"
require "mml"

RSpec.describe Metanorma::Iso::Sts::MathmlBuilder do
  describe ".math_from_stem" do
    it "passes through the Mml::V3::Math model a stem carries" do
      math = Mml::V3::Math.new
      stem = Struct.new(:math).new([math])
      expect(described_class.math_from_stem(stem)).to equal(math)
    end

    it "returns nil when the stem carries no math" do
      stem = Struct.new(:math).new(nil)
      expect(described_class.math_from_stem(stem)).to be_nil
    end
  end

  describe ".inline_formula_from_stem" do
    it "returns nil for nodes without math" do
      struct = Struct.new(:math).new(nil)
      result = described_class.inline_formula_from_stem(struct)
      expect(result).to be_nil
    end

    it "builds a NisoSts::InlineFormula when klass is specified" do
      struct = Struct.new(:math) do
        def class
          Struct.new(:name).new("FmtStemElement")
        end
      end.new(nil)
      result = described_class.inline_formula_from_stem(struct, klass: Sts::NisoSts::InlineFormula)
      expect(result).to be_nil
    end

    it "wraps the stem's math model in the InlineFormula" do
      math = Mml::V3::Math.new
      stem = Struct.new(:math).new([math])
      formula = described_class.inline_formula_from_stem(stem)
      expect(formula).to be_a(Sts::NisoSts::InlineFormula)
      expect(formula.math).to equal(math)
    end
  end
end
