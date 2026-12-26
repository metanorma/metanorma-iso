# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      class Importer
        # Exposes typed properties and text from top-level styled paragraphs.
        class Reader
          IGNORED_FIELDS = %w[TOC PAGEREF REF].freeze
          # Run children that stand for a character in the text as written.
          RUN_CHARACTERS = {
            "tab" => "\t", "br" => "\n", "cr" => "\n",
            "noBreakHyphen" => "\u2011", "softHyphen" => "\u00AD"
          }.freeze

          Word = Uniword::Wordprocessingml
          Ooxml = Uniword::Ooxml
          WordNamespace = Ooxml::Namespaces::WordProcessingML

          # Uniword maps a single w:sym per run; keep every one.
          class Run < Word::Run
            attribute :sym, Word::Symbol, collection: true, initialize_empty: true
            attribute :del_text, Word::DeletedText, collection: true, initialize_empty: true
          end

          class Insertion < Word::Insertion
            attribute :runs, Run, collection: true, initialize_empty: true
          end

          class Deletion < Word::Deletion
            attribute :runs, Run, collection: true, initialize_empty: true
          end

          class MoveRange < Lutaml::Model::Serializable
            attribute :id, :string
            attribute :name, :string

            xml do
              element "moveRange"
              namespace WordNamespace
              map_attribute "id", to: :id
              map_attribute "name", to: :name
            end
          end

          # Teach Lutaml about inline smart tags without changing Uniword's
          # shared paragraph mapping. Their contents use the same run mapping.
          class Paragraph < Word::Paragraph
            attribute :runs, Run, collection: true, initialize_empty: true
            attribute :insertions, Insertion, collection: true, initialize_empty: true
            attribute :deletions, Deletion, collection: true, initialize_empty: true
            # A tracked move destination wraps runs the same way w:ins does.
            attribute :move_tos, Insertion, collection: true, initialize_empty: true
            attribute :move_froms, Deletion, collection: true, initialize_empty: true
            attribute :move_from_starts, MoveRange, collection: true, initialize_empty: true
            attribute :move_from_ends, MoveRange, collection: true, initialize_empty: true
            attribute :move_to_starts, MoveRange, collection: true, initialize_empty: true
            attribute :move_to_ends, MoveRange, collection: true, initialize_empty: true
            attribute :smart_tags, self, collection: true, initialize_empty: true

            xml do
              map_element "moveTo", to: :move_tos
              map_element "moveFrom", to: :move_froms
              map_element "moveFromRangeStart", to: :move_from_starts
              map_element "moveFromRangeEnd", to: :move_from_ends
              map_element "moveToRangeStart", to: :move_to_starts
              map_element "moveToRangeEnd", to: :move_to_ends
              map_element "smartTag", to: :smart_tags
            end
          end

          # Table parts whose cell paragraphs keep the smart tag mapping.
          class TableCell < Word::TableCell
            attribute :paragraphs, Paragraph, collection: true, initialize_empty: true
          end

          # Cells wrapped in a row-level content control (w:tr/w:sdt).
          class CellContent < Lutaml::Model::Serializable
            attribute :cells, TableCell, collection: true, initialize_empty: true

            xml do
              element "sdtContent"
              namespace WordNamespace
              map_element "tc", to: :cells
            end
          end

          class CellContentControl < Lutaml::Model::Serializable
            attribute :content, CellContent

            xml do
              element "sdt"
              namespace WordNamespace
              map_element "sdtContent", to: :content
            end
          end

          class TableRow < Word::TableRow
            attribute :cells, TableCell, collection: true, initialize_empty: true
            attribute :content_controls, CellContentControl, collection: true, initialize_empty: true

            xml do
              map_element "sdt", to: :content_controls
            end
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

          ITEM_PROPS = %r{\AcustomXml/itemProps(\d+)\.xml\z}

          # custom_xml_kinds: [item index, sorted schema URIs] per customXml item.
          attr_reader :core, :body, :custom_xml_kinds

          def initialize(path)
            parts = Uniword::Infrastructure::ZipExtractor.new.extract(path)
            @core = read_part(parts, :core_properties)
            @custom_properties = read_part(parts, :custom_properties)
            @body = document_body(parts)
            @custom_xml_kinds = read_custom_xml_kinds(parts)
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

          # Text as written: special run characters stay in place and tracked
          # insertions are read as accepted; deleted text is left out.
          def text(paragraph)
            @exact = true
            paragraph_text(paragraph)
          ensure
            @exact = false
          end

          def revision_content(paragraph, &)
            @exact = true
            paragraph_text(paragraph, &)
          ensure
            @exact = false
          end

          def revision_text(wrapper)
            wrapper.runs.map { |run| exact_run_text(run, revision: true) }.join
          end

          private

          def read_part(parts, key)
            definition = Ooxml::PartRegistry.find_by_key(key)
            xml = parts[definition.path]
            definition.loader_model.from_xml(xml) if xml
          end

          def read_custom_xml_kinds(parts)
            parts.filter_map do |name, xml|
              index = name[ITEM_PROPS, 1] or next
              refs = Uniword::Customxml::DataStoreItem.from_xml(xml).schema_refs
              [index.to_i, Array(refs&.refs).map(&:uri).sort]
            end.sort_by(&:first)
          end

          def document_body(parts)
            definition = Ooxml::PartRegistry.find_by_key(:document)
            relationships = read_part(parts, :package_rels)&.relationships
            relationship = relationships&.find { |rel| rel.type.to_s.include?(definition.rel_type) }
            xml = parts[relationship&.target&.delete_prefix("/")] || parts[definition.path]
            DocumentPart.from_xml(xml).body if xml
          end

          def paragraph_text(paragraph, &revision)
            extra = { "fldSimple" => paragraph.simple_fields, "smartTag" => paragraph.smart_tags }
            if @exact
              extra["ins"] = paragraph.insertions
              extra["moveTo"] = paragraph.move_tos
            end
            if revision
              extra.merge!(
                "del" => paragraph.deletions, "moveFrom" => paragraph.move_froms,
                "moveFromRangeStart" => paragraph.move_from_starts,
                "moveFromRangeEnd" => paragraph.move_from_ends,
                "moveToRangeStart" => paragraph.move_to_starts,
                "moveToRangeEnd" => paragraph.move_to_ends
              )
            end
            ordered_text(paragraph, extra, &revision)
          end

          def ordered_text(container, extra = {}, &revision)
            elements = {
              "r" => container.runs, "hyperlink" => container.hyperlinks,
              "sdt" => container.sdts
            }.merge(extra).transform_values(&:dup)
            content = container.element_order.filter_map do |entry|
              element = elements[entry.name]&.shift
              next unless element

              revision&.call(entry.name, element) || read_element(element, &revision)
            end
            revision ? content.flatten : content.join
          end

          def read_element(element, &)
            case element
            when Word::Run then read_run(element)
            when Paragraph then paragraph_text(element, &)
            when Word::StructuredDocumentTag then ordered_text(element.content, &) if element.content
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

            return if @fields.any? { |instruction| ignored_field?(instruction) }

            @exact ? exact_run_text(run) : run.text_string
          end

          def exact_run_text(run, revision: false)
            texts = Array(run.text).dup
            symbols = Array(run.sym).dup
            deletions = Array(run.del_text).dup if revision
            run.element_order.filter_map do |entry|
              case entry.name
              when "t" then texts.shift.to_s
              when "delText" then deletions&.shift&.content
              when "sym" then symbol_text(symbols.shift)
              else RUN_CHARACTERS[entry.name]
              end
            end.join
          end

          # The character code as written; font-specific code points are kept.
          def symbol_text(symbol)
            [symbol.char.to_i(16)].pack("U") if symbol&.char
          end

          def ignored_field?(instruction)
            IGNORED_FIELDS.include?(instruction.to_s.split.first&.upcase)
          end
        end
      end
    end
  end
end
