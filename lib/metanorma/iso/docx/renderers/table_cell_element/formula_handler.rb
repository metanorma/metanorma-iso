# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      module Renderers
        module TableCellElement
          # Renders a formula inside a table cell: its equation as the cell's
          # paragraph, then the definitions of its "where" key (the <dl> of
          # the formula, or of its <key>) through the cell dispatcher, which
          # draws one paragraph per dt and dd.
          class FormulaHandler
            include Base
            include ModelUtils

            def render(formula, target)
              ParagraphHandler.new(resolver: @resolver,
                                   inline_renderer: @inline_renderer)
                .render(formula, target)
              key_lists(formula).each { |list| dispatcher.call(list, target) }
            end

            private

            def key_lists(formula)
              key = attribute_value(formula, :key)
              Array(attribute_value(formula, :dl)) +
                Array(attribute_value(key, :dl))
            end
          end
        end
      end
    end
  end
end
