# frozen_string_literal: true

require "time"
require "date"

module Metanorma
  module Iso
    module Docx
      # Builds docProps/core.xml (Dublin Core file metadata) from the
      # document model's bibdata. Replaces template-derived values with
      # values that describe the actual document being generated.
      #
      # Properties set:
      #   dc:title          — composed English title (intro/main/part)
      #   dc:creator        — organization abbreviation or name
      #   cp:lastModifiedBy — same as dc:creator
      #   cp:revision       — version draft number from bibdata (defaults to "1")
      #   dcterms:created   — first created/published/issued date from bibdata
      #   dcterms:modified  — current time
      class CorePropertiesBuilder
        W3CDTF_TYPE = "dcterms:W3CDTF"
        DEFAULT_CREATOR = "ISO"
        DEFAULT_REVISION = "1"

        def initialize(doc_model)
          @model = doc_model
          @bib = doc_model.bibdata
        end

        def build
          Uniword::Ooxml::CoreProperties.new(
            title: dc_title,
            creator: dc_creator,
            last_modified_by: dc_creator,
            revision: revision,
            created: created_property,
            modified: modified_property,
          )
        end

        private

        def dc_title
          language = ::Metanorma::Iso::Document::Language.code(@bib)
          titles = Array(@bib&.title)
          own = titles.select { |title| title.language == language }
          titles = own unless own.empty?
          parts = [title_content(titles, "title-intro"),
                   title_content(titles, "title-main") || title_content(titles, "main"),
                   title_content(titles, "title-part")].compact
          parts.empty? ? nil : parts.join(" — ")
        end

        def dc_creator
          org = copyright_owner_organization ||
                contributor_organization_with_role("publisher") ||
                contributor_organization_with_role("author")
          org_label(org, :abbreviation) || org_label(org, :name) || DEFAULT_CREATOR
        end

        # Word refuses to open a package whose cp:revision is not a
        # positive integer ("unreadable content"), so a revision-date or
        # a dotted draft such as "2.1" falls back to the default.
        def revision
          value = Array(@bib&.version).first&.content.to_s
          /\A0*[1-9]\d*\z/.match?(value) ? value.sub(/\A0+/, "") : DEFAULT_REVISION
        end

        def created_property
          date = bibdate_of_type("created") ||
                 bibdate_of_type("published") ||
                 bibdate_of_type("issued") ||
                 Array(@bib&.date).first
          build_date_property(date_value(date), Uniword::Ooxml::Types::DctermsCreatedType)
        end

        def modified_property
          build_date_property(DateTime.now, Uniword::Ooxml::Types::DctermsModifiedType)
        end

        def copyright_owner_organization
          Array(@bib&.copyright).first&.owner&.first&.organization
        end

        def contributor_organization_with_role(role_type)
          Array(@bib&.contributor).find do |contributor|
            Array(contributor.role).any? { |role| role.type.to_s == role_type }
          end&.organization
        end

        def org_label(org, attribute)
          return nil unless org

          value = Array(org.public_send(attribute)).first
          value = value.content if value.is_a?(Relaton::Bib::LocalizedString)
          value.to_s.strip.empty? ? nil : value.to_s
        end

        def title_content(titles, type)
          titles.find { |title| title.type == type }&.content
        end

        def bibdate_of_type(type_name)
          Array(@bib&.date).find { |date| date.type.to_s == type_name }
        end

        def date_value(date)
          value = date && (date.at || date.from)
          value.to_s
        end

        def build_date_property(value, type_class)
          return nil unless value

          normalized = normalize_w3cdtf(value)
          type_class.new(value: normalized, type: W3CDTF_TYPE)
        end

        # W3CDTF requires YYYY-MM-DDThh:mm:ssZ; bare dates or non-UTC offsets
        # trip Word's strict XSD dateTime validation.
        def normalize_w3cdtf(value)
          parsed = Time.iso8601(value.to_s) rescue nil
          return parsed.getutc.strftime("%Y-%m-%dT%H:%M:%SZ") if parsed

          Date.parse(value.to_s).strftime("%Y-%m-%dT00:00:00Z")
        rescue ArgumentError
          value.to_s
        end
      end
    end
  end
end
