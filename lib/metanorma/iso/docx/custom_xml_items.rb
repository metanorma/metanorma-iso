# frozen_string_literal: true

require "securerandom"

module Metanorma
  module Iso
    module Docx
      # The four custom XML stores used by the classic ISO OSD format. Each
      # payload is a model (CustomXmlPayloads) serialized once, where the
      # package part is written.
      class CustomXmlItems
        METADATA = "http://schemas.microsoft.com/office/2006/metadata"
        PROPERTIES = "#{METADATA}/properties".freeze
        FORMS = "http://schemas.microsoft.com/sharepoint/v3/contenttype/forms"
        CONTENT_TYPE = "#{METADATA}/contentType".freeze
        OFFICE = "http://schemas.openxmlformats.org/officeDocument/2006"
        BIBLIOGRAPHY = "#{OFFICE}/bibliography".freeze
        REL_TYPE = "#{OFFICE}/relationships/customXml".freeze
        XSD = "http://www.w3.org/2001/XMLSchema"

        def apply(document)
          document.custom_xml_items = build
          document.allocator ||= Uniword::Docx::IdAllocator.new
          document.custom_xml_items.each do |item|
            document.allocator.alloc_rid(target: "/#{item.path}", type: REL_TYPE)
          end
        end

        private

        def build
          payloads = [
            [document_management, [PROPERTIES]],
            [form_templates, [FORMS]],
            [content_type_schema, [CONTENT_TYPE, XSD, PROPERTIES]],
            [bibliography_sources, [BIBLIOGRAPHY]],
          ]
          payloads.map.with_index(1) do |(model, namespaces), index|
            Uniword::Docx::CustomXmlItem.new(
              index: index, xml_content: model.to_xml, props_xml: item_props(namespaces),
              rels_xml: item_relationships(index)
            )
          end
        end

        def document_management
          CustomXmlPayloads::DocumentManagementProperties.new(
            document_management: CustomXmlPayloads::DocumentManagement.new(
              flow_signoff_status: CustomXmlPayloads::FlowSignoffStatus.new,
            ),
          )
        end

        def form_templates
          CustomXmlPayloads::FormTemplates.new(
            display: CustomXmlPayloads::FormDisplay.new,
            edit: CustomXmlPayloads::FormEdit.new,
            new: CustomXmlPayloads::FormNew.new,
          )
        end

        # The properties store's schema: a <properties> element whose
        # complex type sequences one unqualified <documentManagement> of
        # any type.
        def content_type_schema
          document_management = CustomXmlPayloads::SchemaElement.new(
            name: "documentManagement", type: "xs:anyType",
          )
          sequence = CustomXmlPayloads::SchemaSequence.new(element: [document_management])
          properties = CustomXmlPayloads::SchemaElement.new(
            name: "properties",
            complex_type: CustomXmlPayloads::SchemaComplexType.new(sequence: sequence),
          )
          CustomXmlPayloads::ContentTypeSchema.new(
            schema: CustomXmlPayloads::Schema.new(
              target_namespace: PROPERTIES, element: [properties]
            ),
          )
        end

        def bibliography_sources
          CustomXmlPayloads::BibliographySources.new
        end

        def item_props(namespaces)
          refs = (namespaces + [CustomXmlPayloads::TYPEFI]).map do |uri|
            Uniword::Customxml::SchemaRef.new(uri: uri)
          end
          Uniword::Customxml::DataStoreItem.new(
            item_id: "{#{SecureRandom.uuid.upcase}}",
            schema_refs: Uniword::Customxml::SchemaRefs.new(refs: refs),
          ).to_xml
        end

        def item_relationships(index)
          relationship = Uniword::Ooxml::Relationships::PackageRelationship.new(
            id: "rId1", type: "#{REL_TYPE}Props", target: "itemProps#{index}.xml",
          )
          Uniword::Ooxml::Relationships::PackageRelationships.new(relationships: [relationship]).to_xml
        end
      end
    end
  end
end
