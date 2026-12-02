# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # Style warnings for wrong indefinite articles before
        # initialisms (ISO House Style): an initialism spelled as
        # letters takes "a" or "an" by the SOUND of the first letter's
        # NAME, never by the letter's spelling: "an ISO standard",
        # "an XML file", "an HTTP request", but "a URL", "a UN
        # resolution", "a PDF form" — U ("you") begins with the
        # consonant sound /j/, and P ("pee") and J ("jay") begin with
        # consonants.
        #
        # The check derives correctness from the complete letter-name
        # pronunciation table below, covering all 26 letters
        # (metanorma-pdfa#131, #132): a matched article is wrong
        # exactly when it contradicts the vowel/consonant sound of the
        # initialism's first letter name, in either direction ("a XML"
        # and "an URL" are both flagged).
        #
        # Initialism-vs-word distinction: this rule applies to
        # initialisms READ AS LETTERS. Acronyms pronounced as words
        # ("RAM" = "ram", "NATO" = "nah-toh") take the article of the
        # word, which a letter-wise table cannot predict; known
        # word-acronyms are exempted. Acronyms are treated as
        # letter-wise by default, matching ISO House Style usage.
        class StyleAbbrevArticlesRule < StyleRule
          code "ISO_63"

          policy category: "Grammar > A or an",
                 rule: "use 'a' or 'an' before an initialism by the sound " \
                       "of its first letter name ('an ISO standard', " \
                       "'a URL')",
                 source: :house_style, mn_category: :style

          # English letter names, keyed by letter: does the letter NAME
          # begin with a vowel sound? This table, not the vowel-letter
          # classification, governs the article for letter-wise
          # initialisms. Note U ("you") is a CONSONANT sound (/j/),
          # W ("double-u") begins with /d/, and Z is "zee" (or "zed").
          FIRST_LETTER_VOWEL_SOUND = {
            "A" => true,  # ay
            "B" => false, # bee
            "C" => false, # see
            "D" => false, # dee
            "E" => true,  # ee
            "F" => true,  # ef
            "G" => false, # gee
            "H" => true,  # aitch
            "I" => true,  # eye
            "J" => false, # jay
            "K" => false, # kay
            "L" => true,  # el
            "M" => true,  # em
            "N" => true,  # en
            "O" => true,  # oh
            "P" => false, # pee
            "Q" => false, # cue
            "R" => true,  # ar
            "S" => true,  # es
            "T" => false, # tee
            "U" => false, # you (consonant /j/)
            "V" => false, # vee
            "W" => false, # double-u (consonant /d/)
            "X" => true,  # ex
            "Y" => false, # why
            "Z" => false, # zee ("zed")
          }.freeze

          # Acronyms conventionally pronounced as words rather than
          # letter sequences; the article follows the word's initial
          # sound ("a RAM chip", "a NATO body", "a SAP system"), so the
          # letter-wise table does not apply to them in either
          # direction.
          WORD_PRONOUNCED = %w[
            RAM NATO LAN NASA SARS SAP SCADA
          ].freeze

          # An initialism is a token of two or more capital letters;
          # the article before it may be "a" or "an" in either case
          # (sentence-initial "A XML file" is in scope).
          ARTICLE_INITIALISM_REGEX = /\b([Aa]n?)\s+([A-Z]{2,})\b/.freeze

          def scan_text(node, text)
            findings = {}
            text.scan(ARTICLE_INITIALISM_REGEX) do |article, initialism|
              expected = expected_article(initialism)
              next if expected.nil? || article.downcase == expected

              findings["#{article} #{initialism}"] = expected
            end
            findings.map do |match, expected|
              build_warning(
                node,
                "wrong article '#{match}': this initialism is pronounced " \
                "letter-wise — use '#{expected}'"
              )
            end
          end

          protected

          # Correct indefinite article for an initialism read
          # letter-wise: "an" when the first letter's name begins with
          # a vowel sound, "a" otherwise. Nil when the table does not
          # apply: word-pronounced acronyms, or an unknown first
          # character.
          def expected_article(initialism)
            return if WORD_PRONOUNCED.include?(initialism)

            vowel = FIRST_LETTER_VOWEL_SOUND[initialism[0]]
            return if vowel.nil?

            vowel ? "an" : "a"
          end
        end
      end
    end
  end
end
