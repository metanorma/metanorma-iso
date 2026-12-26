# frozen_string_literal: true

require "relaton/bib"

module Metanorma
  module Iso
    module Document
      # The edition line of a Relaton bibliographic item: the edition as
      # written ("Second Edition", "zweite Ausgabe"), or the ordinal word
      # of a numeric edition as the presentation translation reads it
      # ("Second edition" for 2).
      module Edition
        WORDS = %w[first second third fourth fifth sixth seventh eighth ninth
                   tenth].freeze

        module_function

        def display(bib)
          return nil unless bib.is_a?(::Relaton::Bib::ItemData)

          editions = Array(bib.edition)
          written = editions.find do |edition|
            text = edition.content.to_s.strip
            !text.empty? && !text.match?(/\A[0-9]+\z/)
          end
          return capitalize_initial(written.content) if written

          edition = editions.first
          return nil unless edition

          number = edition_number(edition)
          number.zero? ? nil : "#{ordinal_word(number)} edition".capitalize
        end

        def edition_number(edition)
          text = edition.content.to_s.strip
          (text.empty? ? edition.number : text).to_i
        end

        def ordinal_word(number)
          WORDS[number - 1] || "#{number}th"
        end

        def capitalize_initial(text)
          text.to_s.strip.sub(/\A[[:lower:]]/, &:upcase)
        end
      end
    end
  end
end
