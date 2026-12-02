# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # Style warning: "will" is not an ISO verbal form. Requirements
        # are expressed with "shall"; statements of permission and
        # possibility use "may" and "can" (StyleAmbigWordsRule covers
        # the ambiguous modals "might", "could" and "need to").
        #
        # Every auxiliary "will" is a verbal form (metanorma-iso#1963):
        # the Directives table bans it for requirements wholesale, so the
        # rule derives "will" + verb-phrase instead of listing four
        # continuations ("will meet", "will provide" and "will result"
        # passed silently). The noun "will" is recognised structurally by
        # a preceding determiner, possessive or quantifier ("the will of
        # the committee", "their will to succeed") and is never flagged.
        # Future-tense narration in informative text is not distinguished
        # from requirement phrasing and will be reported too; the finding
        # is a warning for the editor.
        class StyleVerbalFormsRule < StyleRule
          code "ISO_118"

          policy category: "Verbal forms",
                 rule: "requirements are expressed with 'shall' — not 'will' or other verbal forms",
                 source: :house_style, mn_category: :style

          # "will" + (not) + (be) + verb: any verbal continuation.
          WILL_REGEX = /\bwill(?:\s+not)?\s+(?:be\s+)?[a-z]+\b/i.freeze

          # The closed determiner class of English: articles, possessives,
          # demonstratives and quantifiers, plus the two adjective
          # collocations of the noun ("free will", "good will").
          DETERMINER_BEFORE_REGEX =
            /\b(?:the|an?|his|her|their|its|our|your|my|this|that|these|those|every|each|any|no|some|either|neither|both|free|good|own)\s*\z/i.freeze

          LABEL = "style: '%s' (verbal form: use 'shall' for requirements)".freeze

          def scan_text(node, text)
            text.to_enum(:scan, WILL_REGEX).filter_map do
              match = Regexp.last_match
              next if DETERMINER_BEFORE_REGEX.match?(text[0...match.begin(0)])

              build_warning(node, format(LABEL, match[0]))
            end
          end
        end
      end
    end
  end
end
