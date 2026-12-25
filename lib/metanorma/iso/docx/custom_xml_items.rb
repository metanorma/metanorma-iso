# frozen_string_literal: true

require "securerandom"

module Metanorma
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
        REL_TYPE = "#{OFFICE}/relationships/customXml".freeze
        XSD = "http://www.w3.org/2001/XMLSchema"

        class TypefiNamespace < Lutaml::Xml::Namespace
          uri TYPEFI
          prefix_default "t"
        end

        class BibliographySources < Uniword::Bibliography::Sources
          xml do
            namespace_scope [{ namespace: TypefiNamespace, declare: :always }]
          end
        end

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
            [BibliographySources.new.to_xml, [BIBLIOGRAPHY]],
          ]
          payloads.map.with_index(1) do |(xml, namespaces), index|
            Uniword::Docx::CustomXmlItem.new(
              index: index, xml_content: xml, props_xml: item_props(namespaces),
              rels_xml: item_relationships(index)
            )
          end
        end

        def document_management
          xml_payload do |xml|
            xml.create_and_add_element("properties", prefix: "m",
                                                     attributes: { "xmlns:m" => PROPERTIES, "xmlns:t" => TYPEFI }) do
              xml.documentManagement do
                xml.create_and_add_element("_Flow_SignoffStatus", prefix: "t")
              end
            end
          end
        end

        def form_templates
          xml_payload do |xml|
            xml.FormTemplates("xmlns" => FORMS, "xmlns:t" => TYPEFI) do
              xml.Display
              xml.Edit
              xml.New
            end
          end
        end

        def content_type_schema
          xml_payload do |xml|
            xml.contentTypeSchema("xmlns" => CONTENT_TYPE, "xmlns:t" => TYPEFI) do
              xml.create_and_add_element("schema", prefix: "xs",
                                                   attributes: { "xmlns:xs" => XSD, "targetNamespace" => PROPERTIES }) do
                schema_elements(xml)
              end
            end
          end
        end

        def schema_elements(xml)
          schema_element(xml, "element", name: "properties") do
            schema_element(xml, "complexType") do
              schema_element(xml, "sequence") do
                schema_element(xml, "element", name: "documentManagement", type: "xs:anyType")
              end
            end
          end
        end

        def schema_element(xml, name, **attributes)
          namespace = xml.current_element.namespace
          xml.create_and_add_element(name, attributes: attributes) do
            # The builder can inherit the enclosing contentTypeSchema's
            # default namespace when attaching a child.
            xml.current_element.namespace = namespace
            yield if block_given?
          end
        end

        def xml_payload(&)
          Lutaml::Xml::Builder::Base.build(engine: :nokogiri, &).to_xml
        end

        def item_props(namespaces)
          refs = (namespaces + [TYPEFI]).map { |uri| Uniword::Customxml::SchemaRef.new(uri: uri) }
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
