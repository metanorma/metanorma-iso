# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      module Renderers
        # Renders a Figure block: image (or subfigures), name (caption),
        # and Figurenote-styled notes.
        #
        # Era C template provides:
        #   - Dimension50/75/100 paragraph styles for the image (selected
        #     by image width as a percentage of body width)
        #   - Figuretitle for the caption
        #   - Figurenote for figure-attached notes
        #
        # The renderer relies on the Adapter for image source resolution
        # (data URIs, file paths) and Dimension style selection; those
        # helpers are passed in as a proc so the renderer has no
        # file-system or template-specific knowledge.
        class FigureRenderer
          include Base
          include ModelUtils
          include NoteContent

          BODY_BLOCKS = %i[p ol ul sourcecode].freeze

          def initialize(resolver:, context:, inline_renderer:, walker:,
                         image_renderer:)
            super(resolver: resolver, context: context,
                  inline_renderer: inline_renderer, walker: walker)
            @image_renderer = image_renderer
          end

          def render(figure, doc)
            @context.with_figure do
              if figure_name(figure)
                render_content(figure, doc)
              else
                Anchoring.anchor_first(@context, figure, doc) { render_content(figure, doc) }
              end
            end
          end

          private

          def render_content(figure, doc)
            render_image(figure, doc)
            render_literal(figure, doc)
            render_body_blocks(figure, doc)
            render_subfigures(figure, doc)
            render_name(figure, doc)
            render_notes(figure, doc)
            render_key_list(figure, doc)
          end

          def render_image(figure, doc)
            return unless figure.class.attributes.key?(:image)
            return unless figure.image

            @image_renderer.call(figure.image, doc)
          end

          # A figure whose content is a literal block (<pre>) prints its
          # text in the Code style, line breaks kept.
          def render_literal(figure, doc)
            return unless figure.class.attributes.key?(:pre)

            Array(figure.pre).each do |literal|
              para = build_paragraph(:sourcecode)
              with_preserved_whitespace { @inline_renderer.render(literal, para) }
              doc << para
            end
          end

          # Pseudocode can alternate prose, lists and code. Leave captions,
          # keys and notes to their dedicated renderers.
          def render_body_blocks(figure, doc)
            unless ordered?(figure)
              return BODY_BLOCKS.each { |attr| @walker.walk_attribute(figure, attr, doc) }
            end

            each_ordered_element(figure, allow_filter: BODY_BLOCKS) do |type, child|
              @walker.dispatch(child, doc) if type == :element
            end
          end

          def with_preserved_whitespace
            @inline_renderer.preserve_whitespace = true
            yield
          ensure
            @inline_renderer.preserve_whitespace = false
          end

          def render_subfigures(figure, doc)
            return unless figure.class.attributes.key?(:figure)

            Array(figure.figure).each { |sub| render(sub, doc) }
          end

          def render_name(figure, doc)
            name = figure_name(figure)
            return unless name

            para = build_paragraph(@resolver.figure_title_style)
            with_bookmark(figure, para) do
              @inline_renderer.render(name, para)
            end
            doc << para
          end

          # Era C: figure notes use the Figurenote style (not the
          # generic Noteindent used by body-level notes).
          def render_notes(figure, doc)
            return unless figure.class.attributes.key?(:note)

            Array(figure.note).each do |note|
              Anchoring.anchor_first(@context, note, doc) { render_note(note, doc) }
            end
          end

          def render_note(note, doc)
            label = note.fmt_name || Array(note.name).first
            children = block_children(note)
            if label && !plain_paragraph?(children.first)
              render_note_paragraph(label, doc)
              label = nil
            end
            children.each_with_index do |child, index|
              if plain_paragraph?(child)
                render_note_paragraph(child, doc, index.zero? ? label : nil)
              else
                @walker.dispatch(child, doc)
              end
            end
          end

          def render_note_paragraph(child, doc, label = nil)
            para = build_paragraph(:figure_note)
            if label
              @inline_renderer.render(label, para)
              para << Uniword::Wordprocessingml::Run.new(tab: Uniword::Wordprocessingml::Tab.new)
            end
            @inline_renderer.render(child, para)
            anchor_paragraph(child, para)
            doc << para
          end

          # Era C: figure key lists (a <dl> or <key> child) render as
          # KeyTitle + KeyText paragraphs via DefinitionListRenderer.
          # The :figure zone set by Context#with_figure routes
          # DefinitionListRenderer into its key-list pattern.
          def render_key_list(figure, doc)
            render_inline_dl(figure, doc)
            render_key_element(figure, doc)
          end

          # FigureBlock#dl is a collection (Subfigure#dl a single list):
          # dispatch each list on its own, since the walker drops an Array.
          def render_inline_dl(figure, doc)
            return unless figure.class.attributes.key?(:dl)

            Array(figure.dl).each { |dl| @walker.dispatch(dl, doc) }
          end

          def render_key_element(figure, doc)
            return unless figure.class.attributes.key?(:key)
            return unless figure.key

            render_key_name(figure.key, doc)
            @walker.walk(figure.key, doc)
          end

          # The key's own name ("Key") is a bold keep-with-next paragraph
          # ahead of its entries. It is not KeyTitle, which marks the
          # dt of each dt/dd pair.
          def render_key_name(key, doc)
            return unless key.class.attributes.key?(:name)
            return unless key.name

            para = build_unstyled_paragraph
            para.keep_next
            para << Uniword::Builder::RunBuilder.new.text(collect_text(key.name)).bold
            doc << para
          end

          def figure_name(figure)
            figure.fmt_name || figure.name
          end
        end
      end
    end
  end
end
