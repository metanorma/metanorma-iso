# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      module Renderers
        # Note-shaped blocks: helpers shared by the note renderers.
        # block_children (ModelUtils) yields their blocks, unwrapping the
        # presentation semx wrappers a note can carry them inside.
        module NoteContent
          private

          def single_note_paragraph?(note)
            children = block_children(note)
            children.one? && plain_paragraph?(children.first)
          end

          # A quote is a paragraph subclass but keeps its own block style,
          # so it never takes the inline note label.
          def plain_paragraph?(node)
            node.is_a?(Metanorma::Document::Components::Paragraphs::ParagraphBlock) &&
              !node.is_a?(Metanorma::Document::Components::MultiParagraph::QuoteBlock)
          end
        end
      end
    end
  end
end
