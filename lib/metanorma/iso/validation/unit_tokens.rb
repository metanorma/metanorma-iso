# frozen_string_literal: true

require "unitsdb"

module Metanorma
  module Iso
    module Validation
      # Unitsdb-derived unit token tables, shared by the unit-aware style
      # rules: ISO_121 (a digit licensed by a following unit), ISO_88
      # (range units) and ISO_146 (SI/non-SI ordering). The registry is
      # the Unitsdb database (NIST SP 811 / UnitsML). It loads once per
      # process here, at autoload, never per scanned paragraph.
      #
      # The SI/non-SI split is the registry's own: a unit belongs to a
      # unit system (SI base, SI derived, non-SI acceptable, non-SI not
      # acceptable), and the SI prefixes combine with SI units exactly as
      # the Brochure defines them (prefix symbol + unit symbol).
      #
      # Every presentation Unitsdb records for a symbol counts as a token
      # (unicode "°C", ASCII "degC"). UnitsML product forms keep the two
      # spellings ISO 80000 prints: the middle-dot form ("N·m", "m/s")
      # and the compact form ("Nm", "kWh").
      module UnitTokens
        SI_SYSTEMS = %w[
          si-base SI_compatible SI_derived_non-special SI_derived_special
        ].freeze
        ACCEPTED_NON_SI_SYSTEM = "non-SI_acceptable".freeze
        NON_SI_SYSTEMS = %w[non-SI_nist_acceptable non-SI_not_acceptable].freeze

        # Unitsdb folds NIST SP 811 Table 9 ("units temporarily
        # acceptable": nautical mile, knot, ångström, bar, millimetre of
        # mercury) into its single "non-SI but acceptable" tier. ISO
        # House Style still expects the SI value ahead of these
        # (15 m/s (30 kn), 300 kPa (3 bar)), so ISO_146 keeps them on
        # the flagged side.
        SI_TWIN_EXPECTED = %w[nautical_mile knot angstrom bar mm_Hg].freeze

        # Quantities that carry no SI equivalent: information units (bit,
        # byte, baud) are non-SI in the registry but are never "non-SI
        # values" in the ISO_146 sense.
        NO_SI_EQUIVALENT_QUANTITIES = %w[storage_capacity symbol_rate].freeze

        # Registry gaps: Unitsdb records only the UnitsML form "mi*h^-1"
        # for mile per hour (no "mph") and only the qualified forms
        # "kcal_IT"/"kcal_th" for the kilogram-calorie (no "kcal"). Both
        # are ISO prose symbols the registry cannot supply today.
        REGISTRY_GAPS = %w[mph kcal].freeze

        BINARY_PREFIXES = %w[kibi mebi gibi tebi pebi exbi zebi yobi].freeze
        UNITY_PREFIX = "none".freeze

        # Unitsdb prints the micro prefix as U+03BC (Greek mu); ISO 80000
        # also prints U+00B5 (micro sign). Both forms apply.
        MICRO_PREFIXES = ["μ", "µ"].freeze

        SUPERSCRIPT_DIGITS = { "1" => "¹", "2" => "²", "3" => "³" }.freeze

        # UnitsML slug internals and punctuation never read as a unit in
        # prose ("ft_US_survey", "'_s").
        SLUG_REGEX = /[_"',;<>=~|\\]/.freeze

        module_function

        def database
          Unitsdb.database
        end

        # Units whose unit-system membership includes any of the systems.
        def units_in_systems(*systems)
          database.units.select do |unit|
            system_slugs(unit).any? { |slug| systems.include?(slug) }
          end
        end

        def system_slugs(unit)
          unit.unit_system_reference.to_a.filter_map(&:id)
        end

        def english_names(unit)
          unit.names.to_a.filter_map do |name|
            value = name.value
            value if value && name.lang.to_s.downcase.start_with?("en")
          end
        end

        def quantity_slugs(unit)
          unit.quantity_references.to_a.filter_map { |ref| quantity_slug_by_id[ref.id] }
        end

        def quantity_slug_by_id
          @quantity_slug_by_id ||= database.quantities.flat_map do |quantity|
            quantity.identifiers.to_a.map { |identifier| [identifier.id, quantity.short] }
          end.to_h.freeze
        end

        # SI prefix symbols, binary prefixes and the unity prefix
        # excluded; the micro prefix in both its printed forms.
        def si_prefix_symbols
          @si_prefix_symbols ||= begin
            symbols = database.prefixes.reject do |prefix|
              BINARY_PREFIXES.include?(prefix.short) || prefix.short == UNITY_PREFIX
            end.flat_map do |prefix|
              prefix.symbols.to_a.flat_map { |symbol| [symbol.unicode, symbol.ascii] }
            end.compact.uniq
            (symbols + MICRO_PREFIXES).uniq.freeze
          end
        end

        # Every prose spelling of a unit's symbols. UnitsML expression
        # forms ("m*s^-1", "N*m^2*kg^-2") contribute only their prose
        # forms; the expressions themselves never occur in text.
        def symbols(unit)
          unit.symbols.to_a.flat_map do |symbol|
            [symbol.unicode, symbol.ascii, decode_entities(symbol.html)]
          end.compact.map(&:strip).reject(&:empty?)
            .reject { |sym| sym.match?(SLUG_REGEX) || sym.match?(/\A\d+\z/) }
            .flat_map { |sym| sym.match?(/[\^*]/) ? derived_forms(sym) : [sym, *derived_forms(sym)] }
            .reject { |sym| sym.match?(/[\^*_]/) || sym.match?(/\A\d+\z/) }.uniq
        end

        # Regular English plurals of a unit's English names. The head noun
        # of a compound name sits at either end ("mile per hour",
        # "nautical mile"), so both pluralizations are emitted; the one
        # English does not use never occurs in text. Qualified registry
        # names ("horsepower, electric") are not word forms.
        def word_forms(unit)
          english_names(unit).reject { |name| name.match?(/[(),]/) }.flat_map do |name|
            [name, pluralize(name, 0), pluralize(name, -1)]
          end.uniq
        end

        # ---- Exported tables (frozen, built once) ----

        # Symbols of the SI family units, as Unitsdb prints them; the SI
        # prefixes compose with these by rule (see #si_prefixed_pattern).
        def si_symbols
          @si_symbols ||= units_in_systems(*SI_SYSTEMS).flat_map { |unit| symbols(unit) }.uniq.freeze
        end

        # Symbols of the units accepted for use with the SI (min, L, dB,
        # °, ...): a primary value in one of these needs no SI twin.
        def accepted_symbols
          @accepted_symbols ||= units_in_systems(ACCEPTED_NON_SI_SYSTEM)
            .flat_map { |unit| symbols(unit) }.uniq.freeze
        end

        # A symbol an SI unit or a non-band accepted unit also carries
        # ("min" is both the minute and the sidereal minute) reads as its
        # accepted sense and is never flagged. The band's own symbols are
        # excluded from the subtraction: the band units are accepted-tier
        # in the registry yet stay flagged.
        def non_si_symbols
          @non_si_symbols ||= ((non_si_units.flat_map { |unit| symbols(unit) } + REGISTRY_GAPS)
                               .uniq - si_symbols - accepted_symbols_outside_band).freeze
        end

        def accepted_symbols_outside_band
          @accepted_symbols_outside_band ||= units_in_systems(ACCEPTED_NON_SI_SYSTEM)
            .reject { |unit| SI_TWIN_EXPECTED.include?(unit.short) }
            .flat_map { |unit| symbols(unit) }.uniq.freeze
        end

        def non_si_words
          @non_si_words ||= non_si_units.flat_map { |unit| word_forms(unit) }
            .reject { |word| word.match?(/[()]/) }.uniq.freeze
        end

        # Every unit symbol Unitsdb knows, whatever its class: the set
        # that licenses a digit in ISO_121 and marks a range in ISO_88.
        def all_symbols
          @all_symbols ||= database.units.flat_map { |unit| symbols(unit) }.uniq.freeze
        end

        # The table ISO_146 flags: non-SI units that are not accepted for
        # use with the SI, plus the temporarily acceptable band, minus the
        # quantities that have no SI equivalent.
        def non_si_units
          units = units_in_systems(*NON_SI_SYSTEMS) + units_in_systems(ACCEPTED_NON_SI_SYSTEM).select do |unit|
            SI_TWIN_EXPECTED.include?(unit.short)
          end
          units.reject { |unit| (quantity_slugs(unit) & NO_SI_EQUIVALENT_QUANTITIES).any? }
        end

        def decode_entities(html)
          html&.gsub(/&#(\d+);/) { [$1.to_i].pack("U") }
        end

        # "N·m" -> "Nm", "m*s^-1" -> "m/s", "N*m^2*kg^-2" -> "N·m²/kg²",
        # "m^2" -> "m²".
        def derived_forms(sym)
          forms = []
          compact = sym.delete("·")
          forms << compact if sym.include?("·") && !compact.empty?
          if sym.match?(/\^-\d+\z/) && sym.include?("*")
            numerator, denominator = sym.split("*").partition { |part| part !~ /\^-\d+\z/ }
            quotient = "#{numerator.join('·')}/#{denominator.map { |part| part.sub(/\^-\d+\z/, '') }.join('·')}"
            forms << quotient << quotient.delete("·")
          end
          forms.map! { |form| superscript(form) }
          forms << superscript(sym) if sym.match?(/\^\d/)
          forms.reject { |form| form.match?(/[\^*]/) }.uniq
        end

        def superscript(form)
          form.gsub(/\^(\d)/) { SUPERSCRIPT_DIGITS[$1] || $1 }
        end

        def pluralize(name, head_index)
          words = name.split(" ")
          head = words[head_index]
          words[head_index] = irregular_plural(head) || regular_plural(head)
          words.join(" ")
        end

        def regular_plural(word)
          word.match?(/(s|x|z|ch|sh)\z/i) ? "#{word}es" : "#{word}s"
        end

        def irregular_plural(word)
          { "foot" => "feet" }[word.downcase]&.then { |plural| word =~ /\A[A-Z]/ ? plural.capitalize : plural }
        end
      end
    end
  end
end
