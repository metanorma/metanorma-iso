# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # Style warnings for personal pronouns (ISO House Style:
        # impersonal tone in technical documents). "I", "we", "our",
        # "you", "your", "yours" as standalone words are flagged. The
        # paradigm of English personal pronouns is a closed grammar table
        # and is derived in full (metanorma-iso#1963): the first-person
        # singular set is matched case-sensitively ("I", "me", "my",
        # "mine", "myself"), the third-person set too ("SHE" is a
        # management-system abbreviation), the plural and second-person
        # sets case-insensitively. "us" stays excluded because a
        # case-insensitive match collides with the country code "US";
        # case-sensitive matching avoids lowercase roman-numeral and
        # identifier noise. As with every style warning, the noise level
        # of a quoted string is accepted (severity is a warning).
        class StyleImpersonalRule < StyleRule
          code "ISO_93"

          policy category: "Plain language",
                 rule: "use an impersonal tone; avoid 'I', 'we', 'you' and other personal pronouns",
                 source: :house_style, mn_category: :style

          PRONOUN_SINGULAR_REGEX = /\b(I|me|my|mine|myself)\b/.freeze
          PRONOUN_THIRD_REGEX = /\b(he|him|his|himself|she|her|hers|herself)\b/.freeze
          PRONOUN_PLURAL_REGEX =
            /\b(we|our|ours|ourselves|you|your|yours|yourself|yourselves|they|them|their|theirs|themselves)\b/i.freeze

          def scan_text(node, text)
            [PRONOUN_SINGULAR_REGEX, PRONOUN_THIRD_REGEX, PRONOUN_PLURAL_REGEX].flat_map do |regex|
              findings_for_matches(node, text, regex, "style: '%s' (use impersonal wording)")
            end
          end
        end
      end
    end
  end
end
