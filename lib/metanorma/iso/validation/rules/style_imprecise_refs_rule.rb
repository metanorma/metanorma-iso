# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # Style warnings for imprecise positional references (ISO House
        # Style: cite the element by its identifier -- "see Clause 5",
        # "see Figure 3" -- not "the following clause", "the figure
        # above", "the table below", "the preceding section").
        #
        # The banned phrase is compositional and derived
        # (metanorma-iso#1963): "the" + a positional word (following,
        # preceding, above, below) + a document element noun, in either
        # order.
        class StyleImpreciseRefsRule < StyleRule
          code "ISO_94"

          policy category: "Referencing > References within the document",
                 rule: "cite the element by its identifier, not 'the following clause' or 'the figure above'",
                 source: :house_style, mn_category: :references

          POSITIONAL_WORDS = %w[following preceding above below].freeze
          ELEMENT_NOUNS = %w[
            clause subclause section paragraph figure table annex formula
            chapter note example definition term appendix bibliography
            reference
          ].freeze

          IMPRECISE_REFS_REGEX = /
            \bthe\s+(?:following|preceding)\s+(?:#{ELEMENT_NOUNS.join("|")})s?(?![\w-])
            |\bthe\s+(?:#{ELEMENT_NOUNS.join("|")})s?\s+(?:above|below)(?![\w-])
          /xi.freeze

          def scan_text(node, text)
            findings_for_matches(
              node, text, IMPRECISE_REFS_REGEX,
              "style: '%s' (cite the element by its identifier)"
            )
          end
        end
      end
    end
  end
end
