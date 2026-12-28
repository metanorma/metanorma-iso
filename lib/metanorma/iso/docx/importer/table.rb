# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      class Importer
        # Maps the OSD terminology table onto the ISO document body.
        class Table
          Components = Metanorma::Document::Components
          Tables = Components::Tables
          Sections = Metanorma::Iso::Document::Sections

          attr_reader :revision_cells

          def initialize(reader)
            @reader = reader
            @body = reader.body
            @revision_cells = []
            mapping = DocxStyleMapping.new(template: :dis)
            @title_style = mapping.paragraph_style(:table_title)
            @header_style = mapping.paragraph_style(:table_header_row)
          end

          def build
            source, caption = find_table
            return unless source

            header, *entries = source.rows
            table = Tables::TableBlock.new(
              name: table_name(caption),
              thead: Tables::TableHeadSection.new(tr: [header_row(header)]),
              tbody: Tables::TableBodySection.new(tr: entries.map { |row| body_row(row) }),
            )
            Sections::IsoSections.new(clause: [Sections::IsoClauseSection.new(tables: [table])])
          end

          private

          def find_table
            return unless @body

            paragraphs = @body.paragraphs.each
            tables = @body.tables.each
            caption = nil
            Array(@body.element_order).each do |entry|
              case entry.name
              when "tbl"
                table = tables.next
                return [table, caption] if header?(table.rows.first)

                caption = nil
              when "p"
                caption = title_paragraph(paragraphs.next)
              end
            end
            nil
          end

          def title_paragraph(paragraph)
            paragraph if paragraph.style&.value == @title_style
          end

          def header?(row)
            row && row_cells(row).any? do |cell|
              cell.paragraphs.any? { |paragraph| paragraph.style&.value == @header_style }
            end
          end

          # Direct cells and cells inside row-level content controls, in order.
          def row_cells(row)
            cells = row.cells.dup
            controls = row.content_controls.dup
            Array(row.element_order).flat_map do |entry|
              case entry.name
              when "tc" then [cells.shift]
              when "sdt" then Array(controls.shift&.content&.cells)
              else []
              end
            end
          end

          def table_name(caption)
            Components::Inline::NameWithIdElement.new(text: [@reader.text(caption)]) if caption
          end

          def header_row(row)
            Tables::TextTableRow.new(th: cells(row, Tables::HeaderTableCell))
          end

          def body_row(row)
            Tables::TextTableRow.new(td: cells(row, Tables::TextTableCell))
          end

          def cells(row, type)
            row_cells(row).map do |cell|
              target = type.new(colspan: cell.properties&.grid_span&.value, text: [cell_text(cell)])
              @revision_cells << [cell, target]
              target
            end
          end

          # Same paragraph separator as Uniword's TableCell#text.
          def cell_text(cell)
            cell.paragraphs.map { |paragraph| @reader.text(paragraph) }.join("\n")
          end
        end
      end
    end
  end
end
