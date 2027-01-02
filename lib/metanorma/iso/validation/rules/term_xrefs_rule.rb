# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # ISO_50 / ISO_51: cross-references to terms clauses must come
        # from within a terms context.
        #
        # ISO_50: a terms-clause is referenced from a non-terms context
        #         (only terms clauses can cross-reference other terms).
        # ISO_51: a non-terms clause is referenced from a terms context.
        #
        # A clause or an annex that holds a terms clause counts as one, and
        # so does everything in it.
        class TermXrefsRule < Base
          code "ISO_50" # default; ISO_51 emitted explicitly.

          policy category: "Referencing > References in Clause 3 (Terms and definitions)",
                 rule: "cross-references to terms clauses come only from within terms clauses",
                 source: :house_style, mn_category: :references

          def applicable?(context)
            !context.root.nil?
          end

          def check(context)
            cache = context.walk_cache
            sections = terms_sections(context.root)
            ids = terms_ids(sections, cache)
            in_terms = Set.new.compare_by_identity
            sections.each { |s| in_terms.merge(cache.xrefs(s)) }
            cache.xrefs(context.root).flat_map do |xref|
              target = xref.target.to_s
              check_cross(target, ids.include?(target),
                          in_terms.include?(xref), xref)
            end
          end

          private

          # The terms clauses, and the clauses and annexes that hold one.
          def terms_sections(root)
            sections = root.sections
            clauses = Array(sections&.clause) + Array(root.annex)
            Array(sections&.terms) + clauses.select { |c| terms_inside?(c) }
          end

          # A cross-reference to a term, or to anything else in a terms
          # clause, points to that clause.
          def terms_ids(sections, cache)
            sections.flat_map { |s| cache.nodes_with_id_or_anchor(s) }
              .flat_map { |_node, id, anchor| [id, anchor] }
              .compact.to_set
          end

          def check_cross(target, target_is_terms, parent_is_terms, xref)
            issues = []
            if target_is_terms && !parent_is_terms
              issues << Metanorma::Iso::Validation::Issue.from_finding(
                code: "ISO_50", location: model_location(xref), params: [target]
              )
            elsif !target_is_terms && parent_is_terms
              issues << Metanorma::Iso::Validation::Issue.from_finding(
                code: "ISO_51", location: model_location(xref), params: [target]
              )
            end
            issues
          end
        end
      end
    end
  end
end
