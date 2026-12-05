# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # ISO_56: every xref/@target must resolve to an existing element
        # with @id or @anchor in the document. Flags broken cross-references
        # (ISO House Style, Referencing).
        #
        # Self-contained: builds its own target index via
        # each_node_with_id_or_anchor rather than depending on
        # SharedState ordering (which varies by rule discovery order).
        class BrokenXrefRule < Base
          code "ISO_56"

          policy category: "Referencing > References within the document",
                 rule: "every cross-reference must resolve to an existing element identifier",
                 source: :house_style, mn_category: :references

          def applicable?(context)
            !context.root.nil?
          end

          def check(context)
            targets = collect_all_targets(context)
            issues = []
            context.walk_cache.xrefs(context.root).each do |xref|
              target = xref.target.to_s
              next if target.empty?
              next if targets.include?(target)

              issues << build_issue(location: model_location(xref),
                                    params: [target])
            end
            issues
          end

          private

          def collect_all_targets(context)
            targets = Set.new
            context.walk_cache.nodes_with_id_or_anchor(context.root).each do |_node, id, anchor|
              targets << id if id
              targets << anchor if anchor
            end
            targets
          end
        end
      end
    end
  end
end
