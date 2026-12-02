# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # Style warning: when a quantity carries both an SI and a non-SI
        # value, the SI value comes first and the non-SI value follows
        # in parentheses: "5,6 km (3,5 miles)" (ISO House Style,
        # Quantities and units). A parenthetical that carries the ONLY
        # value+unit of its statement makes the non-SI value primary --
        # the wrong order.
        #
        # The flagged shape is the clean one, and deliberately narrow:
        # a parenthetical whose content is exactly a number and a
        # non-SI unit token, while the text immediately before the open
        # parenthesis carries no unit at all. Anything else passes,
        # including:
        #
        # - "5 km (3,5 miles)": the SI value is primary (correct);
        # - "450 hp (336 kW)": a unit precedes the parenthesis, so the
        #   statement already carries a primary value (the ordering
        #   inside that pair is not judged by this rule);
        # - "(5 km)" and "(3)": parenthetical units outside the non-SI
        #   list and bare digits (citation callouts) pass;
        # - "(see Table 3)": content that is not exactly value+unit.
        #
        # Units are detected against the Unitsdb registry (UnitTokens),
        # anchored to a preceding number so that ordinary words never
        # read as units ("in the range", "A 5 m rope"). Symbol units
        # match case-sensitively ("5 KN" is kilonewtons, not knots); word
        # units match case-insensitively.
        class StyleNonSiOrderRule < StyleRule
          code "ISO_146"

          policy category: "Quantities and units > non-SI units",
                 rule: "the SI-equivalent value comes first and the non-SI " \
                       "value follows in parentheses: 5,6 km (3,5 miles)",
                 source: :house_style, mn_category: :style

          def self.alternation(tokens)
            tokens.sort_by { |token| -token.length }
                  .map { |token| Regexp.escape(token) }.join("|")
          end

          # The flagged set is the Unitsdb registry's (metanorma-iso#1963):
          # every unit the registry records as non-SI and not acceptable
          # for use with the SI, plus the temporarily acceptable band
          # (UnitTokens::SI_TWIN_EXPECTED). The hand lists this replaces
          # misclassified "25 °C (77 °F)" because °C was absent from
          # them. Symbol entries are case-sensitive, word entries
          # (English names and their plurals) case-insensitive.
          #
          # Single ASCII-letter symbols are not flagged values: "(3 a)"
          # reads as a reference far more often than as an are or a year.
          NON_SI_SYMBOL_PATTERN = alternation(UnitTokens.non_si_symbols.grep_v(/\A[A-Za-z]\z/))
          NON_SI_WORD_PATTERN = alternation(UnitTokens.non_si_words)

          # A preceding value in an SI unit — the SI prefixes compose with
          # the SI symbols exactly as the Brochure defines them ("336 kW",
          # "300 kPa") — or in a unit accepted for use with the SI (min,
          # L, dB, ...) means the statement already has its primary
          # value.
          SI_PREFIX_PATTERN = alternation(UnitTokens.si_prefix_symbols)
          SI_SYMBOL_PATTERN = alternation(UnitTokens.si_symbols)
          ACCEPTED_SYMBOL_PATTERN = alternation(UnitTokens.accepted_symbols)
          SI_CARRIER_PATTERN =
            /(?:#{SI_PREFIX_PATTERN})?(?:#{SI_SYMBOL_PATTERN})(?![A-Za-z])/.freeze

          # A parenthetical whose content is exactly a value and a
          # non-SI unit (word forms case-insensitive; an abbreviation
          # symbol may carry its "s" plural, "5 lbs").
          PAREN_REGEX = /\(([^()]{1,80})\)/.freeze
          VALUE_UNIT_REGEX =
            /\A\s*\d+(?:[.,]\d+)?\s+(?:#{NON_SI_SYMBOL_PATTERN})s?\s*\z/.freeze
          VALUE_UNIT_WORD_REGEX =
            /\A\s*\d+(?:[.,]\d+)?\s+(?:#{NON_SI_WORD_PATTERN})\s*\z/i.freeze

          LABEL = "style: the non-SI value '(%s)' has no preceding SI " \
                  "value; state the SI value first and the non-SI value " \
                  "in parentheses".freeze

          def scan_text(node, text)
            issues = []
            text.to_enum(:scan, PAREN_REGEX).each do
              match = Regexp.last_match
              content = match[1]
              next unless value_unit?(content)
              next if unit_carrier?(preceding_value_text(text, match.begin(0)))

              issues << build_warning(node, format(LABEL, content))
            end
            issues
          end

          private

          # A parenthetical carrying the non-SI value.
          def value_unit?(content)
            content.match?(VALUE_UNIT_REGEX) ||
              content.match?(VALUE_UNIT_WORD_REGEX)
          end

          # SI (optionally prefixed), accepted-with-SI and non-SI units
          # alike anchored to a preceding number: a bare word never reads
          # as a unit ("in the range"). Case-sensitive on symbol units;
          # word forms match case-insensitively.
          def unit_carrier?(window)
            number = /\d(?:[\d.,]*\d)?\s*/
            window.match?(/#{number}#{SI_CARRIER_PATTERN}/) ||
              window.match?(/#{number}(?:#{ACCEPTED_SYMBOL_PATTERN})(?![A-Za-z])/) ||
              window.match?(
                /#{number}(?:#{NON_SI_SYMBOL_PATTERN})(?![A-Za-z])/
              ) ||
              window.match?(/#{number}(?:#{NON_SI_WORD_PATTERN})/i)
          end

          # The text immediately before the open parenthesis: back to
          # the previous sentence boundary, capped at 120 characters,
          # with earlier parentheticals blanked out -- a preceding
          # parenthetical is a value in the wrong position, not a
          # primary value that licenses the next one.
          def preceding_value_text(text, index)
            window = text[0...index].to_s.gsub(PAREN_REGEX, " ")
            window = window.split(/(?<=[.;:!?])\s/).last || ""
            window[-120..] || window
          end
        end
      end
    end
  end
end
