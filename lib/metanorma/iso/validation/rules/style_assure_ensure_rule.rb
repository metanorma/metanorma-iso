# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # Style warnings for "assure"/"ensure" confusion (ISO House
        # Style): "ensure" removes doubt about a thing or a clause
        # ("ensure that the measurement is traceable"), "assure"
        # removes doubt in a person ("assure the user").
        #
        # Conservative by construction: "assure/assures/assured" is
        # flagged only when its object is a thing — a "that" clause, a
        # closed list of data/quality nouns, or an article plus a noun
        # that is not a person reference (person reference is derived:
        # agentive suffix or the closed irregular residue, see below).
        # "Assure the user", "assure the investigator" and friends pass.
        class StyleAssureEnsureRule < StyleRule
          code "ISO_71"

          policy category: "Grammar",
                 rule: "use 'ensure' (not 'assure') when the object is a " \
                       "thing or a that-clause; 'assure' is reserved for " \
                       "people ('assure the user')",
                 source: :house_style, mn_category: :style

          ASSURE_THAT_REGEX = /\bassure[ds]?\s+that\b/i.freeze

          ASSURE_OBJECT_REGEX =
            /\bassure[ds]?\s+(?:the|a|an)\s+([a-z]+)(?:\s+([a-z]+))?\b/i.freeze

          ASSURED_NOUN_REGEX =
            %r{\bassured\s+(?:data|quality|accuracy|results?|performance|values?|operation|compliance)\b}i.freeze

          # Person reference is derived, not enumerated (metanorma-iso#1963):
          # a noun denotes a person when it carries a productive agentive
          # suffix of English, or is in the closed residue of person nouns
          # built without one. The suffix class covers every agent noun
          # the hand list missed ("assure the investigator/engineer/
          # technician/pilot", which the list flagged as things).
          #
          #   -er/-or  user, reader, owner, investigator, operator
          #   -ist     scientist, specialist, cyclist
          #   -ian     technician, librarian, physician
          #   -ant/-ent applicant, assistant, client, student, president
          #            (the -ment nominals are things, never persons)
          #   -ee      employee, trainee, nominee, referee
          #   -eer     engineer, volunteer, pioneer
          #   -eur     amateur, entrepreneur, connoisseur
          #   -man/-woman/-person  chairman, spokeswoman, contact person
          AGENTIVE_SUFFIX_REGEX =
            /\A(?:\w+(?:er|or|ist|ian|ant|(?<!m)ent|ee|eer|eur|man|woman|person))\z/i.freeze

          # Suffixed nouns that are not persons.
          NON_PERSON_SUFFIXED_NOUNS = %w[
            guarantee settee rupee goatee tee fee tree spree melee jubilee
            matinee liqueur grandeur
          ].freeze

          # Person nouns without an agentive suffix: pronouns, collective
          # and irregular nouns. Closed residue; the agentive class above
          # carries the productive part.
          IRREGULAR_PERSON_NOUNS = %w[
            people person public staff personnel team crew board panel party
            audience readership membership workforce community population
            family household victim witness pilot child children baby adult
            human individual expert consumer colleague peer partner friend
            member delegate candidate advocate graduate representative
            executive authority government agency society association
            everyone anyone somebody someone nobody everybody
          ].freeze

          # The one noun-modifier position the object may carry: a
          # participle or adjective ("the investigating officer", "the
          # responsible authority"). Any other first word is the head.
          MODIFIER_SUFFIX_REGEX =
            /\A\w+(?:ing|ed|ive|al|ous|ic|able|ible|ful|less|ary)\z/i.freeze

          # Strip the duplicated json_* text copies so each paragraph
          # contributes its prose exactly once.
          def prose_exclusions
            super + %i(json_type json_content)
          end

          def scan_text(node, text)
            findings_for_matches(
              node, text, ASSURE_THAT_REGEX,
              "style: '%s' (use 'ensure that' for clauses)"
            ) + findings_for_matches(
              node, text, ASSURED_NOUN_REGEX,
              "style: '%s' (use 'ensure' for things)"
            ) + findings_for_inanimate_objects(node, text)
          end

          private

          # "assure(s|d) the|a|an [modifier] X": flag unless the object is
          # a person reference.
          def findings_for_inanimate_objects(node, text)
            text.to_enum(:scan, ASSURE_OBJECT_REGEX).filter_map do
              match = Regexp.last_match
              next if person_object?(match[1], match[2])

              build_warning(
                node,
                "style: 'assure' with a thing as its object " \
                "'#{match[0]}' (use 'ensure')"
              )
            end
          end

          # The first word is the head noun unless it is a modifier
          # shape and the second word is the person head.
          def person_object?(first, second)
            return true if person_noun?(first)
            return false if second.nil?

            first.match?(MODIFIER_SUFFIX_REGEX) && person_noun?(second)
          end

          # A plural object noun ("assure the users") is the same
          # reference as its singular.
          def person_noun?(word)
            singular = word.downcase
            candidates = [singular, singular.sub(/ies\z/, "y"),
                          singular.sub(/es\z/, ""), singular.sub(/s\z/, "")]
            return false if (candidates & NON_PERSON_SUFFIXED_NOUNS).any?

            candidates.any? do |candidate|
              candidate.match?(AGENTIVE_SUFFIX_REGEX) || IRREGULAR_PERSON_NOUNS.include?(candidate)
            end
          end
        end
      end
    end
  end
end
