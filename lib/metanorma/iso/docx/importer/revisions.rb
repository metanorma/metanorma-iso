# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      class Importer
        # Converts Word revisions into inline marks on imported paragraphs.
        class Revisions
          Model = Metanorma::Document
          Components = Model::Components
          Sections = Metanorma::Iso::Document::Sections
          Metadata = Components::ContribMetadata::ContributionElementMetadata
          LocalizedString = Components::DataTypes::LocalizedString

          MARKS = {
            "ins" => :add, "del" => :del, "moveFrom" => :del, "moveTo" => :add
          }.freeze

          def initialize(reader)
            @reader = reader
            @move_ranges = { "moveFrom" => {}, "moveTo" => {} }
          end

          def attach(document, cells)
            paragraphs = Array(@reader.body&.paragraphs).filter_map do |source|
              paragraph, revised = convert(source)
              paragraph if revised
            end
            attach_body(document, paragraphs) unless paragraphs.empty?
            cells.each { |source, target| attach_cell(source, target) }
            document
          end

          private

          def attach_body(document, paragraphs)
            document.sections ||= Sections::IsoSections.new(
              clause: [Sections::IsoClauseSection.new],
            )
            document.sections.clause.first.paragraphs = paragraphs
          end

          def attach_cell(source, target)
            converted = source.paragraphs.map { |paragraph| convert(paragraph) }
            return unless converted.any?(&:last)

            target.p = converted.map(&:first)
            target.text = []
          end

          def convert(source)
            content = @reader.revision_content(source) { |tag, node| revision(tag, node) }
            paragraph = Components::Paragraphs::ParagraphBlock.new(text: [], add: [], del: [])
            order = content.each_with_object([]) { |part, entries| append(paragraph, entries, part) }
            paragraph.element_order = order
            [paragraph, paragraph.add.any? || paragraph.del.any?]
          end

          def append(paragraph, order, part)
            case part
            when Model::Elements::Add then paragraph.add << part
            when Model::Elements::Del then paragraph.del << part
            else
              return if part.empty?

              if order.last&.text?
                paragraph.text[-1] += part
              else
                paragraph.text << part
                order << Lutaml::Xml::Element.new("Text", "text")
              end
              return
            end
            tag = part.is_a?(Model::Elements::Add) ? "add" : "del"
            order << Lutaml::Xml::Element.new("Element", tag)
          end

          def revision(tag, node)
            return mark(tag, node) if MARKS.key?(tag)

            side, boundary = tag.split("Range", 2)
            return unless @move_ranges.key?(side) && boundary

            ranges = @move_ranges.fetch(side)
            boundary == "Start" ? ranges[node.id] = node.name : ranges.delete(node.id)
            ""
          end

          def mark(tag, node)
            type = MARKS.fetch(tag) == :add ? Model::Elements::Add : Model::Elements::Del
            type.new(
              text: [@reader.revision_text(node)],
              original_id: move_id(tag, node),
              contrib_metadata: [Metadata.new(date_time: node.date&.to_s,
                                              contributor: contributor(node.author&.to_s))],
            )
          end

          def move_id(tag, node)
            ranges = @move_ranges[tag]
            # Word gives the two wrappers different IDs but shares a range name.
            ranges.values.last || node.id&.to_s if ranges
          end

          def contributor(author)
            return unless author

            name = Model::Relaton::FullName.new(completename: LocalizedString.new(value: [author]))
            Model::Relaton::ContributionInfo.new(person: Model::Relaton::Person.new(name: name))
          end
        end
      end
    end
  end
end
