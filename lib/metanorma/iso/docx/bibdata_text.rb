# frozen_string_literal: true

require "isodoc/i18n"
require "metanorma/iso/i18n"

module Metanorma
  module Iso
    module Docx
      # Builds header/footer text strings from a document model's bibdata.
      #
      # Examples:
      #   header_text   — "ISO/FDIS 5878:2026(E)" (the ISO reference)
      #   copyright     — "© ISO 2026 – All rights reserved"
      #
      # Extracted from Adapter so header/footer composition is testable
      # in isolation and the Adapter stays a thin orchestrator.
      class BibDataText
        DEFAULT_COPYRIGHT_HOLDER = "ISO"
        DEFAULT_COPYRIGHT_YEAR = "2026"
        DEFAULT_LANGUAGE = "en"
        private_constant :DEFAULT_COPYRIGHT_HOLDER, :DEFAULT_COPYRIGHT_YEAR,
                         :DEFAULT_LANGUAGE

        def initialize(model)
          @model = model
        end

        def header
          bib = bibdata
          return "" unless bib

          reference = identifier_of_type(bib, "iso-reference") ||
            identifier_of_type(bib, "iso-with-lang") || dated_identifier(bib)
          return "" unless reference

          draft = header_draft(bib)
          "#{reference}#{draft}"
        end

        # " (draft 2025-01-01)": the version draft value, the label in the
        # document language.
        def header_draft(bib)
          version = Array(bib.version).first
          return nil unless version

          draft = version.draft
          draft = version.content if draft.nil? || draft.to_s.empty?
          draft = version.revision_date if draft.nil? || draft.to_s.empty?
          return nil if draft.nil? || draft.to_s.empty?

          " (#{labels(bib)["draft_label"] || "draft"} #{draft})"
        end

        def copyright
          bib = bibdata
          return default_copyright unless bib

          year = copyright_year(bib) || DEFAULT_COPYRIGHT_YEAR
          holder = publisher_names(bib) || copyright_holder(bib) || DEFAULT_COPYRIGHT_HOLDER
          "© #{holder} #{year} – #{rights_notice(bib)}"
        end

        # A published ISO standard ends with a separate pricing footer (f4).
        # Flavors built on this adapter, such as IEC, have no such page.
        def colophon
          bib = bibdata
          return unless iso_flavor?

          stage = bib.status&.stage
          return unless stage && stage.content.to_i >= 60

          keywords = Array(bib.keyword).filter_map do |keyword|
            Array(keyword.vocab).map(&:content).first || keyword.taxon&.first&.content
          end
          { ics: cover_ics(bib), keywords: keywords,
            price: labels(bib)["price_based_on"] || "Price based on % pages" }
        end

        def cover_ics(bib)
          codes = Array(bib.ext&.ics).filter_map(&:code)
          codes.empty? ? nil : codes.join(", ")
        end

        private

        def labels(bib)
          script = extract_prop(Array(bib.script).first) if bib.respond_to?(:script)
          Metanorma::Iso::I18n.new(language_code(bib), script).get
        end

        def rights_notice(bib)
          lang = language_code(bib)
          return "All rights reserved" if lang == DEFAULT_LANGUAGE

          labels(bib)["all_rights_reserved"] || "All rights reserved"
        end

        def dated_identifier(bib)
          id = extract_prop(primary_identifier(bib), :value)
          return unless id

          "#{with_year(id, copyright_year(bib))}(#{language_code(bib)})"
        end

        def bibdata
          return nil unless attribute?(@model, :bibdata)

          @model.bibdata
        end

        def default_copyright
          "© #{DEFAULT_COPYRIGHT_HOLDER} #{DEFAULT_COPYRIGHT_YEAR} – All rights reserved"
        end

        def identifier_of_type(bib, type)
          return nil unless bib.class.method_defined?(:docidentifier)

          match = Array(bib.docidentifier)
            .find { |d| extract_prop(d, :type).to_s == type }
          value = extract_prop(match, :value)
          value unless value.to_s.empty?
        end

        # A dated identifier ("ISO/FDIS 5878:2026") already carries the
        # year; appending it again gave "ISO/FDIS 5878:2026:2026".
        def with_year(id, year)
          return id if year.nil? || id.end_with?(":#{year}")

          "#{id}:#{year}"
        end

        def primary_identifier(bib)
          return nil unless bib.class.method_defined?(:docidentifier)

          identifiers = Array(bib.docidentifier)
          identifiers.find { |d| extract_prop(d, :primary).to_s == "true" } ||
            identifiers.first
        end

        def copyright_year(bib)
          return nil unless attribute?(bib, :copyright)

          copyrights = Array(bib.copyright)
          return nil unless copyrights.first

          first = copyrights.first
          return nil unless attribute?(first, :from)

          extract_prop(first.from)
        end

        def iso_flavor?
          @model.flavor.nil? || @model.flavor == "iso"
        end

        # The legacy agency line lists all publishers, with ISO first.
        def publisher_names(bib)
          return unless bib.respond_to?(:contributor)

          names = Array(bib.contributor).filter_map do |entry|
            next unless Array(entry.role).any? { |role| role.type == "publisher" }

            organization_name(entry.organization)
          end
          return if names.empty?

          names.uniq.sort_by { |name| name == "ISO" ? 0 : 1 }.join("/")
        end

        def copyright_holder(bib)
          return nil unless attribute?(bib, :copyright)

          copyrights = Array(bib.copyright)
          return nil unless copyrights.first

          first = copyrights.first
          return nil unless attribute?(first, :owner)

          owner = Array(first.owner).first
          organization_name(organization_from_owner(owner))
        end

        def organization_name(org)
          return nil unless org

          abbreviation = organization_abbreviation(org)
          return abbreviation if abbreviation
          return nil unless attribute?(org, :name)

          names = Array(org.name)
          return nil if names.empty?

          extract_prop(names.first) || DEFAULT_COPYRIGHT_HOLDER
        end

        # The footer names the publisher by its abbreviation ("© ISO"),
        # as the Word (DOC) output and the ISO template do.
        def organization_abbreviation(org)
          return nil unless attribute?(org, :abbreviation)

          value = extract_prop(Array(org.abbreviation).first)
          value unless value.to_s.strip.empty?
        end

        # CopyrightOwner wraps the Organization in its +organization+
        # attribute. Older extractions returned the Organization directly,
        # so we handle both shapes for resilience.
        def organization_from_owner(owner)
          return nil unless owner

          return owner unless attribute?(owner, :organization)

          owner.organization
        end

        def language_code(bib)
          return DEFAULT_LANGUAGE unless attribute?(bib, :language)

          langs = Array(bib.language)
          lang = langs.find { |l| l.respond_to?(:current) && l.current.to_s == "true" } || langs.first
          return DEFAULT_LANGUAGE unless lang

          if lang.is_a?(String)
            lang
          elsif lang.is_a?(Lutaml::Model::Serializable)
            extract_prop(lang) || DEFAULT_LANGUAGE
          else
            DEFAULT_LANGUAGE
          end
        end

        def extract_prop(node, attr = nil)
          return nil unless node
          return node.public_send(attr) if attr && attribute?(node, attr)

          if node.is_a?(String)
            node
          elsif node.is_a?(Lutaml::Model::Serializable)
            [:content, :value, :text].each do |a|
              next unless node.class.attributes.key?(a)
              val = node.public_send(a)
              return val.to_s if val.is_a?(String)
              return Array(val).first.to_s if val.is_a?(Array) && !val.empty?
            end
            node.to_s
          end
        end

        # Lutaml models answer their declared attributes; Relaton data items
        # (plain readers) answer their methods.
        def attribute?(object, name)
          return false if object.nil?

          if object.is_a?(Lutaml::Model::Serializable)
            object.class.attributes.key?(name)
          else
            object.class.method_defined?(name)
          end
        end
      end
    end
  end
end
