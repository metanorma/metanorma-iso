# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # Style warning: abbreviated terms are invariant — they are not
        # pluralized by appending "s". This rule deliberately stays
        # narrow: it flags only the doubled-s form "MSSs" (the plural
        # of the abbreviated term "MSS" written as "MSSs"). Broader
        # abbreviated-term pluralization is a high-false-positive
        # context-sensitive check and is out of scope here. The shape is
        # derived, not spelled (metanorma-iso#1963): any abbreviation
        # that already ends in a capital S and then takes a lowercase
        # "s" ("MSSs", "ISSs") is the doubled-s plural.
        class StyleAbbrevPluralRule < StyleRule
          code "ISO_64"

          policy category: "Abbreviated terms",
                 rule: "abbreviated terms are invariant — do not pluralize by appending 's'",
                 source: :house_style, mn_category: :style

          # Case-sensitive: an abbreviation ending in capital S plus a
          # lowercase "s" ("MSSs"); "DVDs" and "SOPs" are regular plurals
          # and pass.
          MSSS_REGEX = /\b[A-Z]{2,}Ss\b/.freeze

          def scan_text(node, text)
            finding_if_match(
              node, text, MSSS_REGEX,
              "style: '%s' (abbreviated terms ending in S are invariant — " \
              "do not append 's')"
            )
          end
        end
      end
    end
  end
end
