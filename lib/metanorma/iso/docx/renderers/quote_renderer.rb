# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      module Renderers
        # Renders a block quote. Era C splits the layout into two styles:
        #   - Disp-quotep     — the quoted body paragraphs
        #   - Disp-quoteattrib — the attribution paragraph (e.g. source)
        #
        # The body is walked via +#@walker+ so multi-paragraph quotes
        # produce one Disp-quotep paragraph per <p> child rather than
        # collapsing into a single run-flattened paragraph.
        class QuoteRenderer
          include Base
          include ModelUtils

          BODY_ATTRS = %i[paragraphs ul ol table dl formula note].freeze
          private_constant :BODY_ATTRS

          def render(quote, doc)
            render_body(quote, doc)
            render_attribution(quote, doc)
          end

          private

          def render_body(quote, doc)
            blocks = body_blocks(quote)
            # A quote holding only inline text (and perhaps notes).
            if blocks.all? { |name, _| name == :note }
              return render_inline_body(quote, doc)
            end

            blocks.each do |name, block|
              case name
              when :paragraphs then render_quote_paragraph(block, doc)
              else @walker.dispatch(block, doc)
              end
            end
          end

          # [attribute, block] pairs in document order.
          def body_blocks(quote)
            names = BODY_ATTRS.to_h do |attr|
              [attr, Array(quote_attr(quote, attr))]
            end
            unless ordered?(quote)
              return names.flat_map { |name, list| list.map { |b| [name, b] } }
            end

            blocks = []
            each_ordered_element(quote, allow_filter: BODY_ATTRS) do |type, obj|
              next unless type == :element

              name, = names.find { |_, list| list.any? { |b| b.equal?(obj) } }
              blocks << [name, obj]
            end
            blocks
          end

          def render_inline_body(quote, doc)
            para = build_paragraph(:quote)
            @inline_renderer.render(quote, para)
            doc << para
            @walker.walk_attribute(quote, :note, doc)
          end

          def render_quote_paragraph(paragraph, doc)
            para = build_paragraph(:quote)
            @inline_renderer.render(paragraph, para)
            anchor_paragraph(paragraph, para)
            doc << para
            @walker.walk_attribute(paragraph, :note, doc)
          end

          def render_attribution(quote, doc)
            attribution = quote_attr(quote, :attribution)
            return unless attribution

            Array(quote_attr(attribution, :p)).each do |p|
              para = build_paragraph(:quote_attributor)
              @inline_renderer.render(p, para)
              anchor_paragraph(p, para)
              doc << para
            end
          end

          def quote_attr(node, attr)
            return nil unless node.class.attributes.key?(attr)

            node.public_send(attr)
          end
        end
      end
    end
  end
end
