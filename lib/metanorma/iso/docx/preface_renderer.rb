# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      # Renders the preface: foreword, introduction, and preface clauses.
      #
      # Era C layout:
      #   - Foreword title with `foreword` paragraph style, wrapped in
      #     Context#with_foreword so child paragraphs pick up the zone
      #   - Introduction title with `introduction` style, wrapped in
      #     Context#with_introduction
      #   - Preface clauses routed through the dispatcher; clauses whose
      #     type is "toc" are skipped (TocBuilder owns them)
      #
      # Extracted from Adapter so Adapter stays a thin orchestrator.
      class PrefaceRenderer
        include Renderers::Base

        TOC_CLAUSE_TYPE = "toc"
        private_constant :TOC_CLAUSE_TYPE

        def initialize(resolver:, context:, inline_renderer:, walker:)
          @resolver = resolver
          @context = context
          @inline_renderer = inline_renderer
          @walker = walker
        end

        # Preface children in the order the source gives them.
        CHILD_ATTRS = %i[abstract foreword introduction clause
                         acknowledgements executivesummary].freeze
        private_constant :CHILD_ATTRS

        def render(preface, doc)
          entries = ordered_children(preface)
          last_foreword = entries.rindex { |attr, _| attr == :foreword }

          entries.each_with_index do |(attr, child), idx|
            case attr
            when :abstract then render_titled_section(child, doc, :foreword)
            when :foreword then render_foreword(child, doc, idx == last_foreword && content_after?(entries, idx))
            when :introduction
              @context.with_introduction do
                render_titled_section(child, doc, :introduction)
              end
            when :clause then render_section_body(child, doc)
            when :acknowledgements, :executivesummary
              render_titled_section(child, doc, :introduction)
            end
          end
        end

        private

        # The foreword zone wraps the title and body; the page break after
        # the last foreword is drawn only when something renders after it.
        def render_foreword(foreword, doc, page_break)
          @context.with_foreword do
            render_titled_section(foreword, doc, :foreword)
            doc.page_break if page_break
          end
        end

        def content_after?(entries, idx)
          entries[(idx + 1)..].any?
        end

        # [attr, child] pairs in source order, TOC clauses dropped. Walks
        # element_order by element name, so the dual clause/content mapping
        # of IsoPreface cannot draw a clause twice; children the order
        # record does not cover follow in declaration order.
        def ordered_children(preface)
          queues = CHILD_ATTRS.to_h do |attr|
            items = preface.class.attributes.key?(attr) ? Array(preface.public_send(attr)).compact : []
            [attr, items.dup]
          end

          entries = []
          Array(preface.respond_to?(:element_order) ? preface.element_order : nil).each do |el|
            next unless el.respond_to?(:element?) && el.element?

            attr = el.name.to_s.to_sym
            queue = queues[attr]
            entries << [attr, queue.shift] if queue && !queue.empty?
          end
          queues.each { |attr, queue| queue.each { |child| entries << [attr, child] } }

          entries.reject { |attr, child| attr == :clause && toc_clause?(child) }
        end

        def render_titled_section(section, doc, style_key)
          title = section.fmt_title || section.title
          return render_section_body(section, doc) unless title

          para = build_paragraph(style_key)
          with_bookmark(section, para) { @inline_renderer.render(title, para) }
          doc << para
          @walker.walk(section, doc)
        end

        def render_section_body(section, doc)
          Renderers::Anchoring.anchor_first(@context, section, doc) do
            @walker.walk(section, doc)
          end
        end

        def toc_clause?(clause)
          return false unless clause.class.attributes.key?(:type)

          clause.type == TOC_CLAUSE_TYPE
        end
      end
    end
  end
end
