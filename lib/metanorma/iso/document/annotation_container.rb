# frozen_string_literal: true

module Metanorma
  module Iso::Document
    # ISO's annotation container. The Standoc model maps only <p> inside an
    # <annotation>, so review comments whose body is a list (the ISO model
    # document's guidance comments are all <ul>) parsed empty and the DOCX
    # comments came out blank. This model also keeps <ul> and <ol>.
    class AnnotationContainer < Lutaml::Model::Serializable
      class Annotation < Lutaml::Model::Serializable
        attribute :id, :string
        attribute :anchor, :string
        attribute :reviewer, :string
        attribute :from, :string
        attribute :to, :string
        attribute :type, :string
        attribute :date, :string
        attribute :semx_id, :string
        attribute :paragraphs,
                  Metanorma::Document::Components::Paragraphs::ParagraphBlock,
                  collection: true
        attribute :unordered_lists,
                  Metanorma::Document::Components::Lists::UnorderedList,
                  collection: true
        attribute :ordered_lists,
                  Metanorma::Document::Components::Lists::OrderedList,
                  collection: true

        xml do
          element "annotation"
          # keep the body's element order (p / ul / ol interleave)
          ordered
          map_attribute "id", to: :id
          map_attribute "anchor", to: :anchor
          map_attribute "reviewer", to: :reviewer
          map_attribute "from", to: :from
          map_attribute "to", to: :to
          map_attribute "type", to: :type
          map_attribute "date", to: :date
          map_attribute "semx-id", to: :semx_id
          map_element "p", to: :paragraphs
          map_element "ul", to: :unordered_lists
          map_element "ol", to: :ordered_lists
        end
      end

      attribute :annotations, Annotation, collection: true

      xml do
        element "annotation-container"
        map_element "annotation", to: :annotations
      end
    end
  end
end
