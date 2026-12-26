# frozen_string_literal: true

require "yaml"
require "isodoc/i18n"
require "metanorma/iso/i18n"

module Metanorma
  module Iso
    module Docx
      # Generates ISO-specific custom properties (docProps/custom.xml) from
      # the document model's bibdata. These 20 properties are required by
      # ISO's Typefi publishing pipeline for document identification.
      class DocumentProperties
        # rubocop:disable Metrics/ClassLength
        PROPERTY_DEFS = [
          ["intro",              :lpwstr, :title_intro],
          ["main",               :lpwstr, :title_main],
          ["compl",              :lpwstr, :title_complement],
          ["full",               :lpwstr, :title_full],
          ["proj-id",            :i4,     :project_id],
          ["release-version",    :lpwstr, :release_version],
          ["ident-originator",   :lpwstr, :ident_originator],
          ["ident-doc-type",     :lpwstr, :ident_doc_type],
          ["ident-doc-number",   :i4,     :ident_doc_number],
          ["ident-part-number",  :i4,     :ident_part_number],
          ["ident-edition",      :i4,     :ident_edition],
          ["ident-version",      :i4,     :ident_version],
          ["content-language",   :lpwstr, :content_language],
          ["doc-ref",            :lpwstr, :doc_ref],
          ["comm-ref",           :lpwstr, :comm_ref],
          ["secretariat",        :lpwstr, :secretariat],
          ["copyright-statement", :lpwstr, :copyright_statement],
          ["copyright-year",     :lpwstr, :copyright_year],
          ["copyright-holder",   :lpwstr, :copyright_holder],
          ["self-uri",           :lpwstr, :self_uri],
        ].freeze

        FMTID = "{D5CDD505-2E9C-101B-9397-08002B2CF9AE}"

        DEFAULT_STAGE_ABBREVIATION = "IS"

        def initialize(doc_model, template: :dis, language: nil)
          @model = doc_model
          @bib = doc_model.bibdata
          @template = template
          @language = language
        end

        def build
          properties = PROPERTY_DEFS.each_with_index.filter_map do |(name, type, extractor), i|
            value = extract_property(extractor)
            next unless value

            build_property(name, type, value, i + 2)
          end

          Uniword::Ooxml::CustomProperties.new(properties: properties)
        end

        private

        def extract_property(key)
          case key
          when :title_intro then title_intro
          when :title_main then title_main
          when :title_complement then title_complement
          when :title_full then title_full
          when :project_id then project_id
          when :release_version then release_version
          when :ident_originator then ident_originator
          when :ident_doc_type then ident_doc_type
          when :ident_doc_number then ident_doc_number
          when :ident_part_number then ident_part_number
          when :ident_edition then ident_edition
          when :ident_version then ident_version
          when :content_language then content_language
          when :doc_ref then doc_ref
          when :comm_ref then comm_ref
          when :secretariat then secretariat
          when :copyright_statement then copyright_statement
          when :copyright_year then copyright_year
          when :copyright_holder then copyright_holder
          when :self_uri then self_uri
          end
        end

        def build_property(name, type, value, pid)
          case type
          when :lpwstr
            Uniword::Ooxml::CustomProperty.new(
              fmtid: FMTID, pid: pid, name: name,
              lpwstr: Uniword::Ooxml::Types::VariantTypes::VtLpwstr.new(value: value.to_s),
            )
          when :i4
            Uniword::Ooxml::CustomProperty.new(
              fmtid: FMTID, pid: pid, name: name,
              i4: Uniword::Ooxml::Types::VariantTypes::VtI4.new(value: value.to_i),
            )
          end
        end

        def title_intro
          en_title("title-intro")
        end

        def title_main
          en_title("title-main")
        end

        def title_complement
          en_title("title-part")
        end

        def title_full
          intro = en_title("title-intro")
          main = en_title("title-main")
          part = en_title("title-part")
          prefix = en_title("title-part-prefix")
          parts = [intro, main].compact
          result = parts.join(" — ")
          if part
            result += " — "
            result += "#{prefix}: " if prefix
            result += part
          end
          result.empty? ? nil : result
        end

        def project_id
          number = @bib&.ext&.structuredidentifier&.project_number&.content
          number&.to_i
        end

        def release_version
          stage = extract_stage
          return nil unless stage

          stage_abbreviations[stage / 10 * 10] || DEFAULT_STAGE_ABBREVIATION
        end

        def ident_originator
          owner = Array(@bib&.copyright).first&.owner&.first
          name = owner&.organization&.name&.first&.content
          name.nil? || name.empty? ? "ISO" : name
        end

        def ident_doc_type
          doctype = extract_doctype
          return nil unless doctype

          doctype_abbreviations[doctype] || doctype.upcase
        end

        def ident_doc_number
          @bib&.docnumber&.to_i
        end

        def ident_part_number
          value = primary_identifier_content
          return nil unless value

          match = value.match(/(\d+):(\d+)/) || value.match(/-(\d+)\s/)
          match ? match[1].to_i : nil
        end

        def ident_edition
          edition = @bib&.edition
          return nil unless edition

          number = edition.number
          return number.to_i if number && !number.to_s.empty?

          edition.content.to_s.to_i
        end

        def ident_version
          version = Array(@bib&.version).first
          return 1 unless version

          value = version.content.to_s
          value.to_i > 0 ? value.to_i : 1
        end

        def content_language
          ::Metanorma::Iso::Document::Language.code(@bib, preferred: @language)
        end

        def doc_ref
          value = primary_identifier_content
          return nil unless value

          lang = content_language
          value.include?("(#{lang})") ? value : "#{value}(#{lang})"
        end

        def comm_ref
          parts = Array(@bib&.contributor).filter_map do |contributor|
            next unless committee_contributor?(contributor)

            Array(contributor.organization&.subdivision).filter_map do |sub|
              committee_identifier(sub)
            end
          end.flatten
          parts.empty? ? nil : parts.join("/")
        end

        def secretariat
          Array(@bib&.contributor).each do |contributor|
            next unless Array(contributor.role).any? do |role|
              Array(role.description).map(&:content).include?("secretariat")
            end

            Array(contributor.organization&.subdivision).each do |sub|
              next unless sub.type.to_s.casecmp("secretariat").zero?

              name = Array(sub.name).map(&:content).join
              return name unless name.empty?
            end
          end
          nil
        end

        def copyright_statement
          Metanorma::Iso::I18n.new(content_language, nil).get["all_rights_reserved"] || "All rights reserved"
        end

        def copyright_year
          copyright = Array(@bib&.copyright).first
          return nil unless copyright

          from = copyright.from
          from.nil? || from.to_s.empty? ? nil : from.to_s
        end

        def copyright_holder
          copyright = Array(@bib&.copyright).first
          return nil unless copyright

          name = copyright.owner&.first&.organization&.name&.first&.content
          name.nil? || name.empty? ? "ISO" : name
        end

        def self_uri
          uri = Array(@bib&.source).first
          uri&.content
        end

        # ── Helpers ──

        def primary_identifier_content
          identifiers = Array(@bib&.docidentifier)
          primary = identifiers.find(&:primary) || identifiers.first
          primary&.content
        end

        def committee_contributor?(contributor)
          Array(contributor.role).any? do |role|
            Array(role.description).map(&:content).include?("committee")
          end
        end

        def committee_identifier(subdivision)
          identifiers = Array(subdivision.identifier)
          (identifiers.find { |i| i.type == "full" } || identifiers.first)&.content
        end

        def doctype_abbreviations
          @doctype_abbreviations ||= document_metadata.fetch("doctype_abbreviations", {})
        end

        def stage_abbreviations
          @stage_abbreviations ||= begin
            raw = document_metadata.fetch("stage_abbreviations", {})
            raw.each_with_object({}) { |(k, v), h| h[k.to_i] = v }
          end
        end

        def document_metadata
          @document_metadata ||= begin
            path = DocxTemplates.document_metadata_path(@template)
            File.exist?(path) ? YAML.load_file(path) : {}
          end
        end

        def en_title(type)
          titles = Array(@bib&.title)
          title = titles.find { |t| t.type == type && t.language == "en" } ||
            titles.find { |t| t.type == type }
          title&.content
        end

        def extract_stage
          stage = ::Metanorma::Iso::Document::Stage.of(@bib)&.content.to_s.strip
          stage.empty? ? nil : stage.to_i
        end

        def extract_doctype
          ::Metanorma::Iso::Document::Doctype.code(@bib)
        end
      end
    end
  end
end
