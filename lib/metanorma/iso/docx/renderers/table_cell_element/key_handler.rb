# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      module Renderers
        module TableCellElement
          # Renders a <key> that sits straight in a table cell (the key row
          # of a data-object table): its name ("Key") as a bold cell
          # paragraph, then its paragraphs and definition list, in source
          # order, through the cell dispatcher. The dl draws one paragraph
          # per dt and dd.
          class KeyHandler
            include Base
            include ModelUtils

            def render(key, target)
              render_name(key, target)
              children(key).each { |child| dispatcher.call(child, target) }
            end

            private

            def render_name(key, target)
              name = attribute_value(key, :name)
              return unless name

              para = Uniword::Builder::ParagraphBuilder.new
              para.style = @resolver.paragraph_style(target.style_key) if target.style_key
              para.keep_next
              para << Uniword::Builder::RunBuilder.new.text(collect_all_text(name)).bold
              target << para
            end

            # Everything but the name, in document order when the parse kept
            # it; paragraphs before the list otherwise.
            def children(key)
              name = attribute_value(key, :name)
              ordered = []
              each_ordered_element(key) do |type, obj|
                ordered << obj if type == :element && !obj.equal?(name)
              end
              return ordered unless ordered.empty?

              attribute_collection(key, :p) + Array(attribute_value(key, :dl))
            end
          end
        end
      end
    end
  end
end
