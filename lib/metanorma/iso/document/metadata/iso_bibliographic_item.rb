# frozen_string_literal: true

module Metanorma
  module Iso::Document
    module Metadata
      class IsoBibliographicItem < Lutaml::Model::Serializable
        attribute :doc_identifier, DocIdentifier, collection: true
        attribute :titles, AbstractTitle, collection: TitleCollection
        attribute :type, :string
        attribute :fetched, Metanorma::Document::Relaton::DateTime
        attribute :uri, Metanorma::Document::Relaton::TypedUri, collection: true
        attribute :source, :string, collection: true
        attribute :docnumber, :string
        attribute :contributor, Metanorma::Document::Relaton::ContributionInfo,
                  collection: true
        attribute :edition_variants, Metanorma::Document::Relaton::Edition,
                  collection: true, initialize_empty: true
        attribute :edition, Metanorma::Document::Relaton::Edition,
                  method: :unlocalised_edition
        attribute :version, Metanorma::Document::Relaton::VersionInfo
        attribute :note, Metanorma::Document::Relaton::TypedNote,
                  collection: true
        attribute :language, LanguageElement, collection: true
        attribute :script, ScriptElement, collection: true
        attribute :abstract, Metanorma::Document::Components::DataTypes::FormattedString,
                  collection: true
        attribute :status, IsoDocumentStatus
        attribute :copyright, Metanorma::Document::Relaton::CopyrightAssociation,
                  collection: true
        attribute :relation, Metanorma::Document::Relaton::DocumentRelation,
                  collection: true
        attribute :formattedref, Metanorma::Document::Components::DataTypes::FormattedString
        attribute :date, Metanorma::Document::Relaton::BibliographicDate,
                  collection: true
        attribute :place, :string, collection: true
        attribute :ext, IsoBibDataExtensionType
        attribute :keyword, Metanorma::Document::Relaton::KeywordType,
                  collection: true
        attribute :series, Metanorma::Document::Relaton::SeriesType,
                  collection: true
        attribute :editorialgroup, Metanorma::Standoc::Document::Metadata::EditorialGroupType
        attribute :semx_id, :string
        attribute :schema_version, :string

        # --- Cover identity facts -------------------------------------
        # Derived cover facts exposed to Liquid templates through the
        # model's auto-generated Drop (lutaml-model `liquid` mapping);
        # templates read cover.<key> directly off the model.

        def cover_tc_docnumbers
          doc_identifier.select { |i| i.type == "iso-tc" }.filter_map(&:value)
        end

        def cover_docnumber_undated
          doc_identifier.find { |i| i.type == "iso-undated" }&.value
        end

        def cover_stage_abbreviation
          ext&.stagename&.abbreviation.to_s
        end

        # isodoc parity: the cover "Date:" is the version revision-date,
        # else the "updated" date. Published/created dates are not used.
        def cover_published_date
          revision = version&.revision_date.to_s
          return revision unless revision.empty?

          published = date.find { |d| d.type == "updated" }
          return nil unless published

          raw = published.on || published.text
          raw = raw.content if raw.respond_to?(:content) && raw.content
          raw = raw.to_s if raw.respond_to?(:strftime)
          raw.to_s
        end

        # isodoc parity: the "(draft …)" cover info line is driven by the
        # bibdata <version> element (its text is the draft identifier),
        # not by the stage; the updated date is appended only when it
        # differs from the draft identifier.
        def cover_draftinfo
          draft = version&.draft.to_s.strip
          draft = version&.content.to_s.strip if draft.empty?
          return nil if draft.empty?

          info = " (#{draft_label} #{draft}"
          revdate = cover_published_date.to_s
          info += ", #{revdate}" if !revdate.empty? && revdate != draft
          "#{info})"
        end

        # The "draft" word is the document language's i18n label
        # (isodoc draft_label: "brouillon" in French), not fixed English.
        def draft_label
          langs = Array(language)
          lang = (langs.find { |l| l.current.to_s == "true" } || langs.first)&.value.to_s
          lang = "en" if lang.empty?
          (@draft_labels ||= {})[lang] ||= begin
            IsoDoc::Iso::I18n.new(lang, "Latn").get["draft_label"] || "draft"
          rescue LoadError, NameError, Errno::ENOENT
            "draft"
          end
        end

        # Keep the XML collection in source order. Callers can still supply
        # either one edition or the whole list through edition:.
        def initialize(attributes = {}, _options = {})
          key = attributes.key?(:edition) ? :edition : "edition"
          if attributes.key?(key)
            attributes = attributes.dup
            attributes[:edition_variants] = editions_list(attributes.delete(key))
          end
          super
        end

        def edition=(value)
          self.edition_variants = editions_list(value)
        end

        def editions_list(value)
          value.is_a?(Array) ? value : [value].compact
        end
        private :editions_list

        def unlocalised_edition
          plain = edition_variants.select { |e| e.language.to_s.empty? }
          plain.find { |e| !number_only?(e) } || plain.first || edition_variants.first
        end

        # Released metanorma editions have no numberonly attribute.
        def number_only?(edition)
          edition.respond_to?(:numberonly) && edition.numberonly == "true"
        end

        def cover_edition_display
          selected = edition
          content = selected&.content.to_s.strip
          # When the number is a separate localised copy, the unlocalised
          # text supplies the wording (including any revision details).
          if selected&.language.to_s.empty? && content.match?(/\D/) && localised_number?
            return content.capitalize
          end

          # Presentation XML already applies the publisher's edition labels.
          english = edition_variants.find { |e| e.language == "en" }&.content.to_s
          return english.capitalize unless english.empty?

          return nil if content.empty?
          return content.capitalize if content.match?(/\D/) || content.to_i.zero?

          ordinals = %w[first second third fourth fifth sixth seventh
                        eighth ninth tenth]
          word = ordinals[content.to_i - 1] || "#{content}th"
          "#{word} edition".capitalize
        end

        def localised_number?
          edition_variants.any? do |copy|
            !copy.language.to_s.empty? && copy.content.to_s.match?(/\A\d+\z/)
          end
        end
        private :localised_number?

        def cover_secretariat
          subdivision_text_for("secretariat", :name)
        end

        def cover_ics
          codes = Array(ext&.ics).filter_map(&:code)
          codes.empty? ? nil : codes.join(", ")
        end

        def cover_committee_identifier
          # The committee subdivision carries the full chain ("TC 34/SC
          # 4/WG 4") as the identifier typed "full"; prefer it over the
          # bare TC code.
          subdivision_text_for("committee", :identifier_full) ||
            subdivision_text_for("committee", :identifier)
        end

        def subdivision_text_for(role_description, kind)
          Array(contributor).each do |entry|
            described = Array(entry.role).any? do |role|
              Array(role.description).map(&:value).join.include?(role_description)
            end
            next unless described

            Array(entry.organization&.subdivision).each do |sub|
              if kind == :name
                name = Array(sub.name).first&.content
                name = Array(name).join
                return name unless name.empty?
              elsif kind == :identifier_full
                full = Array(sub.identifier).find { |i| i.type == "full" }
                value = full&.value.to_s
                return value unless value.empty?
              else
                value = Array(sub.identifier).first&.value.to_s
                return value unless value.empty?
              end
            end
          end
          nil
        end

        xml do
          element "bibdata"
          ordered
          map_attribute "type", to: :type
          map_attribute "schema-version", to: :schema_version
          map_element "fetched", to: :fetched
          map_element "title", to: :titles
          map_element "uri", to: :uri
          map_element "link", to: :source
          map_element "docidentifier", to: :doc_identifier
          map_element "docnumber", to: :docnumber
          map_element "contributor", to: :contributor
          map_element "edition", to: :edition_variants
          map_element "version", to: :version
          map_element "note", to: :note
          map_element "language", to: :language
          map_element "script", to: :script
          map_element "abstract", to: :abstract
          map_element "status", to: :status
          map_element "copyright", to: :copyright
          map_element "relation", to: :relation
          map_element "formattedref", to: :formattedref
          map_element "date", to: :date
          map_element "place", to: :place
          map_element "ext", to: :ext
          map_element "keyword", to: :keyword
          map_element "series", to: :series
          map_element "editorial-group", to: :editorialgroup
          map_attribute "semx-id", to: :semx_id
        end

        # Keep each flavor's default fields, but store the full edition list
        # under the original key instead of serialising the cover reader.
        def self.default_mappings(format)
          mapping = super
          return mapping unless %i[yaml hash].include?(format)

          mapping.mappings_hash.delete("edition_variants")
          mapping.map "edition", to: :edition_variants
          mapping
        end

        json do
          map "doc_identifier", to: :doc_identifier
          map "titles", to: :titles
          map "type", to: :type
          map "status", to: :status
          map "source", to: :source
          map "abstract", to: :abstract
          map "ext", to: :ext
        end

        def title_for(language = "en")
          return nil unless titles

          if titles.is_a?(TitleCollection)
            titles.for_language(language)
          elsif titles.is_a?(Array)
            titles.find do |t|
              lang = safe_attr(t, :language) || safe_attr(t, :lang)
              lang == language
            end
          end
        end

        def title
          @title ||= title_for("en")
        end
        liquid do
          map "tc_docnumber", to: :cover_tc_docnumbers
          map "docnumber_undated", to: :cover_docnumber_undated
          map "draftinfo", to: :cover_draftinfo
          map "edition_display", to: :cover_edition_display
          map "revdate", to: :cover_published_date
          map "editorialgroup", to: :cover_committee_identifier
          map "secretariat", to: :cover_secretariat
          map "stage_abbreviation", to: :cover_stage_abbreviation
          map "ics", to: :cover_ics
        end
      end
    end
  end
end
