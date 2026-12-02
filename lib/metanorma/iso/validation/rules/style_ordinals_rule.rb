# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # Style warnings for ordinal adverbs (ISO House Style: use
        # "first", "second", "third", not "firstly", "secondly",
        # "thirdly"). The ordinal paradigm of English is closed and
        # regular (metanorma-iso#1963): an ordinal adverb is any ordinal
        # word with "ly", including the hyphenated compounds, so the
        # rule derives the whole class instead of listing three members.
        class StyleOrdinalsRule < StyleRule
          code "ISO_106"

          policy category: "Numbers, values and dates > Numbers",
                 rule: "write first, second, third rather than firstly, secondly, thirdly",
                 source: :house_style, mn_category: :style

          ORDINAL_WORDS = %w[
            first second third fourth fifth sixth seventh eighth ninth tenth
            eleventh twelfth thirteenth fourteenth fifteenth sixteenth
            seventeenth eighteenth nineteenth twentieth thirtieth fortieth
            fiftieth sixtieth seventieth eightieth ninetieth hundredth
            thousandth millionth
          ].freeze
          ORDINAL_TENS = %w[twenty thirty forty fifty sixty seventy eighty ninety].freeze

          ORDINAL_ADVERBS_REGEX =
            /\b(?:(?:#{ORDINAL_TENS.join("|")})[-\s])?(?:#{ORDINAL_WORDS.join("|")})ly\b/i.freeze

          def scan_text(node, text)
            findings_for_matches(
              node, text, ORDINAL_ADVERBS_REGEX,
              "style: '%s' (use the ordinal: 'first', 'second', 'third')"
            )
          end
        end
      end
    end
  end
end
