# frozen_string_literal: true

module Metanorma
  module Iso
    module Docx
      # The payloads of the classic ISO OSD custom XML stores, as models.
      # Each store serializes once, where the package part is written.
      module CustomXmlPayloads
        TYPEFI = "http://www.typefi.com".freeze

        class TypefiNamespace < Lutaml::Xml::Namespace
          uri TYPEFI
          prefix_default "t"
        end

        class PropertiesNamespace < Lutaml::Xml::Namespace
          uri "http://schemas.microsoft.com/office/2006/metadata/properties"
          prefix_default "m"
        end

        class FormsNamespace < Lutaml::Xml::Namespace
          uri "http://schemas.microsoft.com/sharepoint/v3/contenttype/forms"
        end

        class ContentTypeNamespace < Lutaml::Xml::Namespace
          uri "http://schemas.microsoft.com/office/2006/metadata/contentType"
        end

        class SchemaNamespace < Lutaml::Xml::Namespace
          uri "http://www.w3.org/2001/XMLSchema"
          prefix_default "xs"
          element_form_default :qualified
          attribute_form_default :unqualified
        end

        # Every store root carries the Typefi declaration whether or not
        # the payload uses it (the OSD interchange form).
        TYPEFI_SCOPE = [{ namespace: TypefiNamespace, declare: :always }].freeze

        class FlowSignoffStatus < Lutaml::Model::Serializable
          xml do
            element "_Flow_SignoffStatus"
            namespace TypefiNamespace
          end
        end

        # Local elements of the properties schema are unqualified.
        class DocumentManagement < Lutaml::Model::Serializable
          attribute :flow_signoff_status, FlowSignoffStatus

          xml do
            element "documentManagement"
            map_element "_Flow_SignoffStatus", to: :flow_signoff_status
          end
        end

        class DocumentManagementProperties < Lutaml::Model::Serializable
          attribute :document_management, DocumentManagement

          xml do
            element "properties"
            namespace PropertiesNamespace
            namespace_scope TYPEFI_SCOPE
            map_element "documentManagement", to: :document_management
          end
        end

        class FormDisplay < Lutaml::Model::Serializable
          xml do
            element "Display"
            namespace FormsNamespace
          end
        end

        class FormEdit < Lutaml::Model::Serializable
          xml do
            element "Edit"
            namespace FormsNamespace
          end
        end

        class FormNew < Lutaml::Model::Serializable
          xml do
            element "New"
            namespace FormsNamespace
          end
        end

        class FormTemplates < Lutaml::Model::Serializable
          attribute :display, FormDisplay
          attribute :edit, FormEdit
          attribute :new, FormNew

          xml do
            element "FormTemplates"
            namespace FormsNamespace
            namespace_scope TYPEFI_SCOPE
            map_element "Display", to: :display
            map_element "Edit", to: :edit
            map_element "New", to: :new
          end
        end

        class SchemaSequence < Lutaml::Model::Serializable
          attribute :element, "Metanorma::Iso::Docx::CustomXmlPayloads::SchemaElement",
                              collection: true

          xml do
            element "sequence"
            namespace SchemaNamespace
            map_element "element", to: :element
          end
        end

        class SchemaComplexType < Lutaml::Model::Serializable
          attribute :sequence, SchemaSequence

          xml do
            element "complexType"
            namespace SchemaNamespace
            map_element "sequence", to: :sequence
          end
        end

        class SchemaElement < Lutaml::Model::Serializable
          attribute :name, :string
          attribute :type, :string
          attribute :complex_type, SchemaComplexType

          xml do
            element "element"
            namespace SchemaNamespace
            map_attribute "name", to: :name
            map_attribute "type", to: :type
            map_element "complexType", to: :complex_type
          end
        end

        class Schema < Lutaml::Model::Serializable
          attribute :target_namespace, :string
          attribute :element, SchemaElement, collection: true

          xml do
            element "schema"
            namespace SchemaNamespace
            namespace_scope [{ namespace: SchemaNamespace, declare: :always }]
            map_attribute "targetNamespace", to: :target_namespace
            map_element "element", to: :element
          end
        end

        class ContentTypeSchema < Lutaml::Model::Serializable
          attribute :schema, Schema

          xml do
            element "contentTypeSchema"
            namespace ContentTypeNamespace
            namespace_scope TYPEFI_SCOPE
            map_element "schema", to: :schema
          end
        end

        class BibliographySources < Uniword::Bibliography::Sources
          xml do
            namespace_scope TYPEFI_SCOPE
          end
        end
      end
    end
  end
end
