# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # ISO_29: document must contain a Scope clause (sections/clause
        # with type="scope"). Flags when no clause in sections has that type.
        class ScopePresenceRule < Base
          code "ISO_29"

          policy category: "Document structure",
                 rule: "the document must contain a Scope clause",
                 source: :directives, directives: "14.3",
                 mn_category: :structure
          # Amendments and technical corrigenda are not freestanding
          # standards; the full-standard structure contract does not
          # apply to them (metanorma/metanorma-pdfa#130).
          exempt_doctypes "amendment", "technical-corrigendum"

          def applicable?(context)
            !context.root.nil?
          end

          def check(context)
            clauses = Array(context.root.sections&.clause)
            return [] if clauses.any? { |clause| scope_clause?(clause) }

            [build_issue(location: "IsoSections", params: [])]
          end

          private

          def scope_clause?(clause)
            clause.type == "scope"
          end
        end
      end
    end
  end
end
