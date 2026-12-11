# frozen_string_literal: true

module IsoDoc
  module Iso
    module Docx
      class Importer
        # Flags the known content defects of OSD DOCX files. It only logs:
        # the imported text is never changed.
        class Defects
          CATEGORY = "OSD import"

          MESSAGES = {
            "OSD_1" => { category: CATEGORY, severity: 2,
                         error: "frozen line-break hyphen kept as written: %s" },
            "OSD_2" => { category: CATEGORY, severity: 2,
                         error: "stray trailing ' /' separator kept as written: %s" },
            "OSD_3" => { category: CATEGORY, severity: 2,
                         error: "language name %s is in English; the native name is %s" },
            "OSD_4" => { category: CATEGORY, severity: 2,
                         error: "synonym separator %s differs from the table's usual %s: %s" },
            "OSD_5" => { category: CATEGORY, severity: 2,
                         error: "duplicated customXml item %s ignored (same kind as item %s)" },
          }.freeze

          NATIVE_LANGUAGES = {
            "French" => "Français", "Russian" => "Русский",
            "German" => "Deutsch", "Chinese" => "中文"
          }.freeze
          ANGLICIZED = /\b(#{NATIVE_LANGUAGES.keys.join('|')})\b/i
          GERMAN = /\b(?:Deutsch|German|Allemand)\b|немецк/i
          # 'concen- tration': a hyphen left before a space and a lowercase continuation.
          SPACED_HYPHEN = /[[:alpha:]]-[[:blank:]]+[[:lower:]]/
          # 'Gas-gemisches': a German noun joined to a lowercase continuation.
          GERMAN_HYPHEN = /\b[[:upper:]][[:lower:]]*-[[:lower:]]/
          TRAILING_SLASH = %r{[[:blank:]]/[[:blank:]]*\z}
          SEPARATORS = {
            "'; '" => /;[[:blank:]]/, "'/'" => %r{/(?![[:blank:]]*\z)}, "','" => /,/
          }.freeze

          def initialize(reader, log)
            @reader = reader
            @log = log
            @log.add_msg(MESSAGES.to_h { |key, message| [key.to_sym, message.dup] })
          end

          def check(document)
            clause = Array(document.sections&.clause).first
            table = Array(clause&.tables).first
            check_table(table) if table
            check_custom_xml
            document
          end

          private

          def check_table(table)
            label = table_label(table)
            header_row = Array(table.thead&.tr).first
            header = Array(header_row&.th).map { |cell| cell.text.join }
            header.each_with_index do |text, column|
              check_language_names(text, "#{label}, header, column #{column + 1}")
            end
            german = header.each_index.select { |column| GERMAN.match?(header[column]) }
            cells = body_cells(table, label)
            cells.each { |text, column, location| check_cell(text, location, german.include?(column)) }
            check_separators(cells)
          end

          def table_label(table)
            name = Array(table.name&.text).join
            name.split(/[[:blank:]]+[—–-][[:blank:]]+/, 2).first.to_s.strip.then { |label| label.empty? ? "Table" : label }
          end

          def body_cells(table, label)
            Array(table.tbody&.tr).each_with_index.flat_map do |row, index|
              Array(row.td).each_with_index.map do |cell, column|
                [cell.text.join, column, "#{label}, row #{index + 1}, column #{column + 1}"]
              end
            end
          end

          def check_language_names(text, location)
            text.scan(ANGLICIZED).flatten.uniq.each do |name|
              native = NATIVE_LANGUAGES.find { |english, _| english.casecmp?(name) }.last
              add("OSD_3", location, name, native)
            end
          end

          def check_cell(text, location, german)
            hyphen = text[SPACED_HYPHEN] || (text[GERMAN_HYPHEN] if german)
            add("OSD_1", location, quoted(text)) if hyphen
            add("OSD_2", location, quoted(text)) if TRAILING_SLASH.match?(text)
          end

          # Flags each cell whose synonym separator is not the one most
          # cells of the table use.
          def check_separators(cells)
            found = cells.filter_map do |text, _, location|
              kinds = SEPARATORS.select { |_, pattern| pattern.match?(text) }.keys
              [text, location, kinds] unless kinds.empty?
            end
            usual = found.flat_map(&:last).tally.max_by(&:last)&.first
            found.each do |text, location, kinds|
              (kinds - [usual]).each { |kind| add("OSD_4", location, kind, usual, quoted(text)) }
            end
          end

          def check_custom_xml
            seen = {}
            @reader.custom_xml_kinds.each do |index, kind|
              next if kind.empty?

              if seen.key?(kind)
                add("OSD_5", "customXml/item#{index}.xml", index, seen[kind])
              else
                seen[kind] = index
              end
            end
          end

          def quoted(text)
            "'#{text}'"
          end

          def add(key, location, *params)
            @log.add(key, location, params: params.map(&:to_s))
          end
        end
      end
    end
  end
end
