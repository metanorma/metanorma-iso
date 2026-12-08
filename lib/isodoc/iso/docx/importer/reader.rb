# frozen_string_literal: true

module IsoDoc
  module Iso
    module Docx
      class Importer
        # Exposes typed properties and text from top-level styled paragraphs.
        class Reader
          IGNORED_FIELDS = %w[TOC PAGEREF REF].freeze

          Word = Uniword::Wordprocessingml
          Ooxml = Uniword::Ooxml
          WordNamespace = Ooxml::Namespaces::WordProcessingML

          # Teach Lutaml about inline smart tags without changing Uniword's
          # shared paragraph mapping. Their contents use the same run mapping.
          class Paragraph < Word::Paragraph
            attribute :smart_tags, self, collection: true, initialize_empty: true

            xml do
              map_element "smartTag", to: :smart_tags
            end
          end

          # Table parts whose cell paragraphs keep the smart tag mapping.
          class TableCell < Word::TableCell
            attribute :paragraphs, Paragraph, collection: true, initialize_empty: true
          end

          class TableRow < Word::TableRow
            attribute :cells, TableCell, collection: true, initialize_empty: true
          end

          class Table < Word::Table
            attribute :rows, TableRow, collection: true, initialize_empty: true
          end

          class Body < Lutaml::Model::Serializable
            attribute :paragraphs, Paragraph, collection: true, initialize_empty: true
            attribute :tables, Table, collection: true, initialize_empty: true

            xml do
              element "body"
              namespace WordNamespace
              ordered
              map_element "p", to: :paragraphs
              map_element "tbl", to: :tables
            end
          end

          class DocumentPart < Lutaml::Model::Serializable
            attribute :body, Body

            xml do
              element "document"
              namespace WordNamespace
              map_element "body", to: :body
            end
          end

          attr_reader :core, :body

          def initialize(path)
            parts = Uniword::Infrastructure::ZipExtractor.new.extract(path)
            @core = read_part(parts, :core_properties)
            @custom_properties = read_part(parts, :custom_properties)
            @body = document_body(parts)
            @fields = []
          end

          def custom_title(name)
            property = @custom_properties&.properties&.find do |item|
              item.name == name
            end
            property&.value.to_s.strip
          end

          def each_paragraph
            # The body mapping only reads top-level paragraphs, so it skips
            # TOC galleries while retaining content controls within paragraphs.
            Array(@body&.paragraphs).each do |paragraph|
              text = paragraph_text(paragraph).strip
              yield paragraph.style&.value, text unless text.empty?
            end
          end

          def text(paragraph)
            paragraph_text(paragraph)
          end

          private

          def read_part(parts, key)
            definition = Ooxml::PartRegistry.find_by_key(key)
            xml = parts[definition.path]
            definition.loader_model.from_xml(xml) if xml
          end

          def document_body(parts)
            definition = Ooxml::PartRegistry.find_by_key(:document)
            relationships = read_part(parts, :package_rels)&.relationships
            relationship = relationships&.find { |rel| rel.type.to_s.include?(definition.rel_type) }
            xml = parts[relationship&.target&.delete_prefix("/")] || parts[definition.path]
            DocumentPart.from_xml(xml).body if xml
          end

          def paragraph_text(paragraph)
            ordered_text(paragraph, "fldSimple" => paragraph.simple_fields,
                                    "smartTag" => paragraph.smart_tags)
          end

          def ordered_text(container, extra = {})
            elements = {
              "r" => container.runs, "hyperlink" => container.hyperlinks,
              "sdt" => container.sdts
            }.merge(extra).transform_values(&:dup)
            container.element_order.filter_map do |entry|
              element = elements[entry.name]&.shift
              read_element(element) if element
            end.join
          end

          def read_element(element)
            case element
            when Word::Run then read_run(element)
            when Paragraph then paragraph_text(element)
            when Word::StructuredDocumentTag then ordered_text(element.content) if element.content
            when Word::SimpleField
              read_runs(element.runs) unless ignored_field?(element.instr)
            else read_runs(element.runs)
            end
          end

          def read_runs(runs)
            runs.map { |run| read_run(run) }.join
          end

          def read_run(run)
            case run.field_char&.fldCharType
            when "begin" then @fields.push(+"")
            when "end" then @fields.pop
            else
              return run_content(run)
            end
            nil
          end

          def run_content(run)
            if run.instr_text
              @fields.last&.concat(run.instr_text.to_s)
              return
            end

            run.text_string unless @fields.any? { |instruction| ignored_field?(instruction) }
          end

          def ignored_field?(instruction)
            IGNORED_FIELDS.include?(instruction.to_s.split.first&.upcase)
          end
        end
      end
    end
  end
end
