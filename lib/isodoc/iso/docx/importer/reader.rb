# frozen_string_literal: true

module IsoDoc
  module Iso
    module Docx
      class Importer
        # Exposes typed properties and text from top-level styled paragraphs.
        class Reader
          IGNORED_FIELDS = %w[TOC PAGEREF REF].freeze

          def initialize(package)
            @package = package
            @fields = []
          end

          def core
            @package.core_properties
          end

          def custom_title(name)
            property = @package.custom_properties&.properties&.find do |item|
              item.name == name
            end
            property&.value.to_s.strip
          end

          def each_paragraph
            # The TOC galleries are body content controls, outside this list.
            Array(@package.body&.paragraphs).each do |paragraph|
              text = paragraph_text(paragraph)
              yield paragraph.style&.value, text unless text.empty?
            end
          end

          private

          def paragraph_text(paragraph)
            elements = {
              "r" => paragraph.runs.dup,
              "hyperlink" => paragraph.hyperlinks.dup,
              "fldSimple" => paragraph.simple_fields.dup,
            }
            paragraph.element_order.filter_map do |entry|
              element = elements[entry.name]&.shift
              read_element(element) if element
            end.join.strip
          end

          def read_element(element)
            case element
            when Uniword::Wordprocessingml::Run
              read_run(element)
            when Uniword::Wordprocessingml::SimpleField
              element.runs.map { |run| read_run(run) }.join unless ignored_field?(element.instr)
            else
              element.runs.map { |run| read_run(run) }.join
            end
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
