# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      # Renders document annotations as OOXML comments.
      #
      # Annotations from the model's `annotation_container` are rendered as
      # Word comments (word/comments.xml) with inline range markers
      # (commentRangeStart/commentRangeEnd/commentReference) in the
      # document body.
      #
      # Comment IDs are assigned sequentially during rendering. The inline
      # renderer looks up the mapping from annotation element ID to comment
      # ID via the `comment_id_map` this renderer maintains.
      class CommentRenderer
        include ModelUtils

        # Annotation body elements and the model attribute holding each.
        BODY_ELEMENTS = { "p" => :paragraphs, "ul" => :unordered_lists,
                          "ol" => :ordered_lists }.freeze

        attr_reader :comment_id_map

        def initialize(resolver, inline_renderer)
          @resolver = resolver
          @inline = inline_renderer
          @comment_id_map = {}
          @comment_counter = 0
        end

        # Render all annotations from the annotation_container as comments.
        # Returns the CommentsPart (or nil if no annotations).
        def render(annotation_container, doc)
          return nil unless annotation_container
          return nil unless annotation_container.class.attributes.key?(:annotations)

          annotations = annotation_container.annotations
          return nil if annotations.nil? || annotations.empty?

          comments_part = doc.model.comments || Uniword::CommentsPart.new

          annotations.each do |ann|
            comment_id = next_comment_id

            @comment_id_map[ann.id] = comment_id if ann.id

            comment = Uniword::Comment.new(
              comment_id: comment_id,
              author: ann.reviewer.to_s,
              date: ann.date.to_s,
            )

            comment_texts(ann).each do |text|
              p = Uniword::Wordprocessingml::Paragraph.new
              p.runs << Uniword::Wordprocessingml::Run.new(text: text)
              comment.paragraphs << p
            end

            comments_part.add_comment(comment)
          end

          doc.model.comments = comments_part
          comments_part
        end

        # Look up the DOCX comment ID for a given annotation element ID.
        def lookup_comment_id(annotation_element_id)
          @comment_id_map[annotation_element_id]
        end

        private

        def next_comment_id
          @comment_counter += 1
          @comment_counter.to_s
        end

        # One comment paragraph per annotation paragraph and per list item
        # (prefixed with its list marker), in the annotation's order.
        def comment_texts(ann)
          body_nodes(ann).flat_map do |node|
            node.class.attributes.key?(:listitem) ? list_item_texts(node) : [node_text(node)]
          end.reject { |t| t.nil? || t.strip.empty? }
        end

        # The body's p/ul/ol models in source order (element_order), or in
        # attribute order when the model records none.
        def body_nodes(ann)
          attrs = BODY_ELEMENTS.select { |_, a| ann.class.attributes.key?(a) }
          order = ann.is_a?(Lutaml::Model::Serializable) ? Array(ann.element_order) : []
          names = order.filter_map { |e| e.name if e.is_a?(Lutaml::Xml::Element) }
            .select { |n| attrs.key?(n) }
          if names.empty?
            return attrs.values.flat_map { |a| Array(ann.public_send(a)) }
          end

          seen = Hash.new(0)
          names.filter_map do |n|
            Array(ann.public_send(attrs[n]))[(seen[n] += 1) - 1]
          end
        end

        # nested lists inside a list item
        def list_attrs(node)
          %i[unordered_lists ordered_lists]
            .select { |a| node.class.attributes.key?(a) }
        end

        def list_item_texts(list)
          Array(list.listitem).flat_map do |li|
            marker = li.fmt_name ? node_text(li.fmt_name) : nil
            body = Array(li.paragraphs).map { |p| node_text(p) }
              .reject(&:empty?)
            first = [marker, body.shift].compact.reject(&:empty?).join(" ")
            [first, *body] + list_attrs(li)
              .flat_map { |a| Array(li.public_send(a)) }
              .flat_map { |l| list_item_texts(l) }
          end
        end

        # All text of a model node, whitespace collapsed (comments are plain
        # text runs; inline markup such as erefs and links keeps its text).
        def node_text(node)
          return node.to_s if node.is_a?(String)
          return "" unless node.is_a?(Lutaml::Model::Serializable)

          collect_all_text(node).to_s.gsub(/\s+/, " ").strip
        rescue StandardError
          ""
        end
      end
    end
  end
end
