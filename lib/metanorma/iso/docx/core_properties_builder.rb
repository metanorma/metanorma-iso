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
          return nil unless bib_has?(:titles)

          titles = @bib.titles
          # a bibdata with no <title> parses the collection attribute
          # as a plain (empty) Array — same guard as document_title
          return nil unless titles.is_a?(Metanorma::Iso::Document::Metadata::TitleCollection)

          localized = titles.for_language("en") ||
                      titles.for_language(nil)
          return nil unless localized

          value = localized.to_s
          value.empty? ? nil : value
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
          return DEFAULT_REVISION unless bib_has?(:version)
          return DEFAULT_REVISION unless @bib.version

          value = version_string(@bib.version).to_s
          /\A0*[1-9]\d*\z/.match?(value) ? value.sub(/\A0+/, "") : DEFAULT_REVISION
        end

        def created_property
          date = bibdate_of_type("created") ||
                 bibdate_of_type("published") ||
                 bibdate_of_type("issued") ||
                 bibdate_first
          build_date_property(date_value(date), Uniword::Ooxml::Types::DctermsCreatedType)
        end

        def modified_property
          build_date_property(DateTime.now, Uniword::Ooxml::Types::DctermsModifiedType)
        end

        def copyright_owner_organization
          return nil unless bib_has?(:copyright)

          copyrights = Array(@bib.copyright)
          return nil if copyrights.empty?

          first = copyrights.first
          return nil unless first.class.attributes.key?(:owner)

          owners = Array(first.owner)
          owner = owners.first
          return nil unless owner
          return nil unless owner.class.attributes.key?(:organization)

          owner.organization
        end

        def contributor_organization_with_role(role_type)
          return nil unless bib_has?(:contributor)

          match = Array(@bib.contributor).find do |c|
            next false unless c.class.attributes.key?(:role)

            Array(c.role).any? { |r| role_type_match?(r, role_type) }
          end
          return nil unless match
          return nil unless match.class.attributes.key?(:organization)

          match.organization
        end

        def role_type_match?(role, expected)
          return false unless role
          return role.type.to_s == expected if role.class.attributes.key?(:type)

          role.to_s == expected
        end

        def org_label(org, attribute)
          return nil unless org && org.class.attributes.key?(attribute)

          value = extract_string(Array(org.public_send(attribute)).first)
          value unless value.to_s.strip.empty?
        end

        def bibdate_of_type(type_name)
          return nil unless bib_has?(:date)

          Array(@bib.date).find do |d|
            d.class.attributes.key?(:type) && d.type.to_s == type_name
          end
        end

        def bibdate_first
          return nil unless bib_has?(:date)

          Array(@bib.date).first
        end

        def date_value(date)
          return nil unless date

          %i[on from].each do |attr|
            next unless date.class.attributes.key?(attr)

            val = date.public_send(attr)
            return extract_string(val) if val
          end
          nil
        end

        def version_string(version)
          return version.to_s if version.is_a?(String)
          return nil unless version.is_a?(Lutaml::Model::Serializable)

          %i[draft].each do |attr|
            next unless version.class.attributes.key?(attr)

            val = version.public_send(attr)
            return val.to_s if val.is_a?(String) && !val.empty?
          end

          nil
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

        def extract_string(node)
          return nil unless node
          return node if node.is_a?(String)
          return node.to_s unless node.is_a?(Lutaml::Model::Serializable)

          %i[value content text].each do |attr|
            next unless node.class.attributes.key?(attr)

            val = node.public_send(attr)
            return val.to_s if val.is_a?(String) && !val.empty?
            return Array(val).first.to_s if val.is_a?(Array) && !val.empty?
          end

          node.to_s
        end

        def bib_has?(attr_name)
          @bib && @bib.class.attributes.key?(attr_name)
        end
      end
    end
  end
end
