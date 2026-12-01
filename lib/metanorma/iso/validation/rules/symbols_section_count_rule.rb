# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # ISO_25: at most one Symbols and Abbreviated Terms section, unless
        # this is a vocabulary document (which may have multiple).
        class SymbolsSectionCountRule < Base
          code "ISO_25"

          policy category: "Document structure",
                 rule: "at most one Symbols and Abbreviated Terms section (vocabulary documents excepted)",
                 source: :directives, directives: "17",
                 mn_category: :structure
          # Amendments and technical corrigenda are not freestanding
          # standards; the full-standard structure contract does not
          # apply to them (metanorma/metanorma-pdfa#130).
          exempt_doctypes "amendment", "technical-corrigendum"

          def applicable?(context)
            !context.root.nil?
          end

          def check(context)
            count = enum_count(each_definitions_section(context.root))
            return [] if count <= 1
            return [] if context.state.vocab

            [build_issue(location: "DefinitionSection", params: [])]
          end

          private

          def enum_count(enumerator)
            count = 0
            enumerator.each { count += 1 }
            count
          end
        end
      end
    end
  end
end
