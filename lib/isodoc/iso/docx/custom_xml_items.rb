# frozen_string_literal: true

require "securerandom"

module IsoDoc
  module Iso
    module Docx
      # The four custom XML stores used by the classic ISO OSD format.
      class CustomXmlItems
        TYPEFI = "http://www.typefi.com"
        METADATA = "http://schemas.microsoft.com/office/2006/metadata"
        PROPERTIES = "#{METADATA}/properties".freeze
        FORMS = "http://schemas.microsoft.com/sharepoint/v3/contenttype/forms"
        CONTENT_TYPE = "#{METADATA}/contentType".freeze
        OFFICE = "http://schemas.openxmlformats.org/officeDocument/2006"
        BIBLIOGRAPHY = "#{OFFICE}/bibliography".freeze
        DATA_STORE = "#{OFFICE}/customXml".freeze
        REL_TYPE = "#{OFFICE}/relationships/customXml".freeze
        REL_NS = "http://schemas.openxmlformats.org/package/2006/relationships"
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
            [%(<Sources xmlns="#{BIBLIOGRAPHY}" xmlns:t="#{TYPEFI}"/>), [BIBLIOGRAPHY]],
          ]
          payloads.map.with_index(1) do |(xml, namespaces), index|
            Uniword::Docx::CustomXmlItem.new(
              index: index, xml_content: xml, props_xml: item_props(namespaces),
              rels_xml: item_relationships(index)
            )
          end
        end

        def document_management
          <<~XML
            <m:properties xmlns:m="#{PROPERTIES}" xmlns:t="#{TYPEFI}">
              <documentManagement><t:_Flow_SignoffStatus/></documentManagement>
            </m:properties>
          XML
        end

        def form_templates
          <<~XML
            <FormTemplates xmlns="#{FORMS}" xmlns:t="#{TYPEFI}">
              <Display/><Edit/><New/>
            </FormTemplates>
          XML
        end

        def content_type_schema
          <<~XML
            <contentTypeSchema xmlns="#{CONTENT_TYPE}" xmlns:t="#{TYPEFI}">
              <xs:schema xmlns:xs="#{XSD}" targetNamespace="#{PROPERTIES}">
                <xs:element name="properties">
                  <xs:complexType>
                    <xs:sequence>
                      <xs:element name="documentManagement" type="xs:anyType"/>
                    </xs:sequence>
                  </xs:complexType>
                </xs:element>
              </xs:schema>
            </contentTypeSchema>
          XML
        end

        def item_props(namespaces)
          refs = (namespaces + [TYPEFI]).map { |uri| %(<ds:schemaRef ds:uri="#{uri}"/>) }.join
          <<~XML
            <ds:datastoreItem xmlns:ds="#{DATA_STORE}" ds:itemID="{#{SecureRandom.uuid.upcase}}">
              <ds:schemaRefs>#{refs}</ds:schemaRefs>
            </ds:datastoreItem>
          XML
        end

        def item_relationships(index)
          <<~XML
            <Relationships xmlns="#{REL_NS}">
              <Relationship Id="rId1" Type="#{REL_TYPE}Props" Target="itemProps#{index}.xml"/>
            </Relationships>
          XML
        end
      end
    end
  end
end
