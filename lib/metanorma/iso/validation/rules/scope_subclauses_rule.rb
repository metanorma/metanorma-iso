# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # ISO_39: scope clause must not contain subclauses (should be succinct
        # prose per ISO/IEC DIR 2, 14.4).
        class ScopeSubclausesRule < Base
          code "ISO_39"

          policy category: "Document structure",
                 rule: "the Scope must not contain subclauses",
                 source: :directives, directives: "14.4",
                 mn_category: :structure
          # Amendments and technical corrigenda are not freestanding
          # standards; the full-standard structure contract does not
          # apply to them (metanorma/metanorma-pdfa#130).
          exempt_doctypes "amendment", "technical-corrigendum"

          def applicable?(context)
            !context.root.nil?
          end

          def check(context)
            issues = []
            each_scope_clause(context.root) do |scope|
              subclauses = Array(scope.clause)
              next if subclauses.empty?

              issues << build_issue(location: model_location(scope),
                                    params: [])
            end
            issues
          end

          private

          def each_scope_clause(root)
            return enum_for(__method__, root) unless block_given?

            clauses = Array(root.sections&.clause)
            clauses.each do |clause|
              yield(clause) if clause.type == "scope"
            end
          end
        end
      end
    end
  end
end
