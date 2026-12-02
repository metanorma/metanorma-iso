require "spec_helper"

RSpec.describe Metanorma::Iso::Validation::UnitTokens do
  let(:unitsdb) { Unitsdb.database }

  def printable_slugs(unit)
    unit.symbols.flat_map { |s| [s.unicode, s.ascii] }.compact
        .reject do |sym|
          sym.match?(described_class::SLUG_REGEX) || sym.match?(/[\^*]/) || sym.match?(/\A\d+\z/)
        end
  end

  describe "symbol harvesting (exhaustive over the registry)" do
    it "harvests every printable presentation of every unit" do
      registry = unitsdb.units.flat_map { |unit| printable_slugs(unit) }.uniq
      expect(described_class.all_symbols).to include(*registry)
    end

    it "drops UnitsML expressions and keeps only their prose forms" do
      expect(described_class.all_symbols.grep(/[\^*]/)).to eq([])
    end

    it "places every unit's symbols in its registry system class" do
      si_systems = described_class::SI_SYSTEMS
      unitsdb.units.each do |unit|
        systems = unit.unit_system_reference.map(&:id)
        symbols = described_class.symbols(unit)
        next if symbols.empty?
        if (described_class.quantity_slugs(unit) & described_class::NO_SI_EQUIVALENT_QUANTITIES).any?
          expect(described_class.non_si_symbols).not_to include(*symbols)
          next
        end

        if systems.any? { |slug| si_systems.include?(slug) }
          expect(described_class.si_symbols).to include(*symbols)
        elsif described_class.non_si_units.map(&:short).include?(unit.short)
          # A symbol shared with an SI or a non-band accepted unit reads
          # as that accepted sense and stays out of the flagged set.
          shared = described_class.si_symbols + described_class.accepted_symbols_outside_band
          (symbols - shared).each { |sym| expect(described_class.non_si_symbols).to include(sym) }
          (symbols & shared).each { |sym| expect(described_class.non_si_symbols).not_to include(sym) }
        else
          expect(described_class.accepted_symbols).to include(*symbols)
        end
      end
    end
  end

  describe "the SI / non-SI split" do
    it "flags exactly the not-acceptable units plus the temporarily acceptable band" do
      accepted = unitsdb.units.select do |unit|
        unit.unit_system_reference.any? do |ref|
          ref.id == described_class::ACCEPTED_NON_SI_SYSTEM
        end
      end.map(&:short)
      not_acceptable = unitsdb.units.select do |unit|
        unit.unit_system_reference.any? { |ref| described_class::NON_SI_SYSTEMS.include?(ref.id) }
      end.map(&:short)

      flagged = described_class.non_si_units.map(&:short)
      expect(flagged & accepted).to match_array(described_class::SI_TWIN_EXPECTED)
      expect(flagged - described_class::SI_TWIN_EXPECTED)
        .to all(satisfy { |slug| not_acceptable.include?(slug) })
    end

    it "classes the ISO-accepted-with-SI units as accepted" do
      expect(described_class.accepted_symbols).to include("min", "L", "l", "dB", "eV", "ha", "t", "°")
    end

    it "classes degree Celsius as SI and degree Fahrenheit as non-SI" do
      expect(described_class.si_symbols).to include("°C")
      expect(described_class.non_si_symbols).to include("°F")
    end

    it "keeps information units out of the flagged set" do
      expect(described_class.non_si_symbols).not_to include("bit", "byte", "Bd")
      expect(described_class.non_si_words).not_to include("bit", "byte", "baud")
    end
  end

  describe "SI prefixes" do
    it "carries the Brochure's prefixes and neither the binary nor the unity prefix" do
      prefixes = described_class.si_prefix_symbols
      expect(prefixes).to include("k", "M", "G", "T", "P", "E", "m", "c", "d", "da", "h", "n", "p", "µ", "μ")
      expect(prefixes).not_to include("Ki", "Mi", "Gi", "1")
    end
  end

  describe "derived prose forms" do
    it "turns UnitsML expressions into the forms ISO 80000 prints" do
      unit = unitsdb.units.find { |u| u.short == "meter_per_second" }
      expect(described_class.symbols(unit)).to include("m/s")
      unit = unitsdb.units.find { |u| u.short == "newton_meter" }
      expect(described_class.symbols(unit)).to include("N·m", "Nm")
      unit = unitsdb.units.find { |u| u.short == "square_meter" }
      expect(described_class.symbols(unit)).to include("m²")
    end

    it "keeps both the middle-dot and the compact spelling of products" do
      expect(described_class.accepted_symbols).to include("kW·h", "kWh", "W·h", "Wh")
    end
  end

  describe "word forms" do
    it "derives regular plurals and the head noun at either end" do
      mile = unitsdb.units.find { |u| u.short == "mile" }
      expect(described_class.word_forms(mile)).to include("mile", "miles")
      mph = unitsdb.units.find { |u| u.short == "mile_per_hour" }
      expect(described_class.word_forms(mph)).to include("miles per hour")
      knot = unitsdb.units.find { |u| u.short == "knot" }
      expect(described_class.word_forms(knot)).to include("knot", "knots")
      nautical_mile = unitsdb.units.find { |u| u.short == "nautical_mile" }
      expect(described_class.word_forms(nautical_mile)).to include("nautical miles")
      foot = unitsdb.units.find { |u| u.short == "foot" }
      expect(described_class.word_forms(foot)).to include("feet")
    end

    it "excludes qualified registry names" do
      expect(described_class.non_si_words.grep(/[(),]/)).to eq([])
    end
  end
end
