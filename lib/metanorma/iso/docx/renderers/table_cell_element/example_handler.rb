# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      module Renderers
        module TableCellElement
          # Keep paragraph-only examples inline; render nested blocks as cell
          # siblings because a Word paragraph cannot contain a table or list.
          class ExampleHandler
            include Base
            include ModelUtils
            include BoxWrapper
            include NoteContent

            NESTED_BLOCKS = %w[ul ol dl table note example sourcecode figure formula quote].freeze

            def render(element, target)
              return render_nested(element, target) if nested_blocks?(element)

              children = block_children(element)
              return render_inline(element, target) if children.empty?

              render_paragraphs(children, label_text(element), target)
            end

            private

            # Inline body: the label starts the paragraph, and the example's
            # inline content (text runs and inline elements) follows in order.
            def render_inline(element, target)
              para = Uniword::Builder::ParagraphBuilder.new
              para.style = @resolver.paragraph_style(target.style_key) if target.style_key
              append_label(para, label_text(element), inline: true)
              render_inline_content(element, para)
              target << para
            end

            # The caption leads as its own paragraph; the name and the xref
            # labels are not content and are not printed.
            def render_nested(element, target)
              labels = LABEL_ATTRS.flat_map { |attr| Array(attribute_value(element, attr)) }
              label = label_text(element)
              append_text(label, target) if label
              each_ordered_element(element) do |type, child|
                if type == :text
                  append_text(child, target) unless child.strip.empty?
                elsif labels.none? { |node| node.equal?(child) }
                  dispatcher.call(child, target)
                end
              end
            end

            # The label starts the first paragraph, as in the body example;
            # the hidden name is not printed and later paragraphs stay apart.
            def render_paragraphs(children, label, target)
              children.each_with_index do |child, index|
                para = Uniword::Builder::ParagraphBuilder.new
                para.style = @resolver.paragraph_style(target.style_key) if target.style_key
                append_label(para, label, inline: true) if index.zero?
                @inline_renderer.render(child, para)
                target << para
              end
            end

            def append_text(text, target, label: nil)
              para = Uniword::Builder::ParagraphBuilder.new
              para.style = @resolver.paragraph_style(target.style_key) if target.style_key
              append_label(para, label, inline: true)
              @inline_renderer.add_text(para, text)
              target << para
            end

            def nested_blocks?(element)
              ordered?(element) && element.element_order.any? do |entry|
                entry.element? && NESTED_BLOCKS.include?(entry.name)
              end
            end
          end
        end
      end
    end
  end
end
