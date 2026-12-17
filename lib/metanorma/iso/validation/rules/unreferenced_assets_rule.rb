# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      module Rules
        # ISO_21 / ISO_22: every numbered asset (annex, table, figure,
        # formula) must be cross-referenced at least once via <xref>.
        # Unreferenced assets clutter the document. ISO_22 fires for
        # formulas; ISO_21 for the others.
        class UnreferencedAssetsRule < Base
          code "ISO_21"

          policy category: "Referencing",
                 rule: "every numbered annex, table, figure and formula must be cross-referenced in the text",
                 source: :directives, directives: "20.5, 27.4, 28.4, 29.4",
                 mn_category: :references

          ASSET_TYPES = {
            "Annex" => :annex,
            "Table" => :table,
            "Figure" => :figure,
            "Formula" => :formula
          }.freeze

          CODE_BY_ASSET_NAME = {
            "Annex" => "ISO_21",
            "Table" => "ISO_21",
            "Figure" => "ISO_21",
            "Formula" => "ISO_22"
          }.freeze

          # The two model trees carry unrelated FigureBlock classes
          # (Components::AncillaryBlocks for the ISO model's figures,
          # BasicDocument::AncillaryBlocks for the base model); neither
          # descends from the other, so both must be collected.
          FIGURE_CLASSES = [
            Metanorma::Document::Components::AncillaryBlocks::FigureBlock,
            Metanorma::BasicDocument::AncillaryBlocks::FigureBlock
          ].freeze

          def applicable?(context)
            !context.root.nil?
          end

          def check(context)
            referenced = collect_xref_targets(context.walk_cache, context.root)
            issues = []

            collect_assets(context) do |asset_name, anchor, node|
              next if anchor.nil? || anchor.to_s.empty?
              next if referenced.include?(anchor)
              next if unnumbered?(node)

              issues << build_issue_explicit(asset_name, anchor, node)
            end
            issues
          end

          private

          def collect_xref_targets(cache, root)
            targets = Set.new
            cache.xrefs(root).each { |x| targets << x.target.to_s if x.target }
            targets
          end

          def collect_assets(context)
            yield_each_asset_of_type(context, Metanorma::Iso::Document::Sections::IsoAnnexSection, "Annex") { |n, a, m| yield(m, a, n) }
            yield_each_asset_of_type(context, Metanorma::Document::Components::Tables::TableBlock, "Table") { |n, a, m| yield(m, a, n) }
            FIGURE_CLASSES.each do |klass|
              yield_each_asset_of_type(context, klass, "Figure") { |n, a, m| yield(m, a, n) }
            end
            yield_each_asset_of_type(context, Metanorma::Document::Components::AncillaryBlocks::FormulaBlock, "Formula") { |n, a, m| yield(m, a, n) }
          end

          def yield_each_asset_of_type(context, klass, asset_name)
            context.walk_cache.instances_of(context.root, klass).each do |node|
              anchor = read_anchor_attr(node) || read_id_attr(node)
              yield(node, anchor, asset_name)
            end
          end

          def unnumbered?(node)
            return false unless node.class.method_defined?(:unnumbered)

            value = node.unnumbered
            value == true || value.to_s == "true"
          end

          def build_issue_explicit(asset_name, anchor, node)
            code = CODE_BY_ASSET_NAME.fetch(asset_name)
            Metanorma::Iso::Validation::Issue.from_finding(
              code: code,
              location: model_location(node),
              params: [asset_name, anchor]
            )
          end
        end
      end
    end
  end
end
