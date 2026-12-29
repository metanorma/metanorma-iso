# frozen_string_literal: true

require "glossarist"

module Metanorma
  module Iso
    module Document
      class Builder < ::Metanorma::Document::Builder
        # The document's terminology held as Glossarist concepts — the
        # terminology model: designations with normative status, domain,
        # definition, notes, examples and sources — and transformed into the
        # ISO document's term models (IsoTerm, TermDefinition, TermNote,
        # TermSource) for serialization. Rich block content travels in the
        # Glossarist content strings as the semantic markup serialized by
        # lutaml-model, and is parsed back by the transform.
        class Terminology
          DESIGNATION_ELEMENTS = {
            "preferred" => "preferred",
            "admitted" => "admitted",
            "deprecated" => "deprecates",
          }.freeze

          DESIGNATION_STATUSES = {
            "preferred" => "preferred",
            "admitted" => "admitted",
            "deprecates" => "deprecated",
          }.freeze

          LANGUAGES = {
            "en" => "eng", "fr" => "fra", "de" => "deu", "es" => "spa",
            "ru" => "rus", "ar" => "ara",
          }.freeze

          # A Glossarist concept for a term entry. +designations+ is the
          # entry's designations in source order as [status, name] pairs,
          # +definition+, +notes+ and +examples+ are semantic markup strings
          # of the ISO definition and note models, +sources+ ConceptSource
          # records.
          def self.concept(anchor:, designations:, domain: nil,
                           definition: nil, notes: [], examples: [],
                           sources: [], language: "en")
            code = LANGUAGES[language] || language
            data = Glossarist::ConceptData.new(
              terms: designations.map do |status, name|
                Glossarist::Designation::Expression.new(
                  designation: name, normative_status: status,
                  language: code,
                )
              end,
              domain: domain,
              language_code: code,
              entry_status: "valid",
            )
            data.definition =
              definition ? [Glossarist::DetailedDefinition.new(content: definition)] : []
            data.notes = notes.map do |markup|
              Glossarist::DetailedDefinition.new(content: markup)
            end
            data.examples = examples.map do |markup|
              Glossarist::DetailedDefinition.new(content: markup)
            end
            data.sources = sources
            Glossarist::Concept.new(id: anchor, termid: anchor, data: data)
          end

          def self.source(status:, type: "authoritative", citeas: nil,
                          bibitemid: nil, locality: nil, modification: nil)
            origin = if citeas || bibitemid || locality
                       Glossarist::Citation.new(
                         ref: Glossarist::Citation::Ref.new(source: citeas,
                                                            id: bibitemid),
                         locality: locality,
                       )
                     end
            Glossarist::ConceptSource.new(
              status: status, type: type, origin: origin,
              modification: modification,
            )
          end

          def self.locality(type:, reference_from: nil, reference_to: nil)
            Glossarist::Locality.new(type: type, reference_from: reference_from,
                                     reference_to: reference_to)
          end

          # Transform a Glossarist concept into the ISO term model.
          def self.iso_term(concept)
            data = concept.data
            term = ISO::Terms::IsoTerm.new(
              id: "_#{Metanorma::Utils.random_uuid}",
              anchor: concept.termid || concept.id,
            )
            attach_designations(term, data.terms)
            attach(term, "domain", ISO::Terms::TermDomainElement.new(text: data.domain)) if data.domain
            attach_definition(term, data.definition)
            Array(data.notes).each do |note|
              attach(term, "termnote", ISO::Terms::TermNote.from_xml(note.content))
            end
            Array(data.examples).each do |example|
              attach(term, "termexample", ISO::Terms::TermExample.from_xml(example.content))
            end
            Array(data.sources).each { |source| attach_source(term, source) }
            term
          end

          def self.attach_designations(term, designations)
            Array(designations)
              .group_by(&:normative_status)
              .each do |status, list|
                tag = DESIGNATION_ELEMENTS[status] or next
                list.each do |designation|
                  attach(term, tag, designation_element(designation.designation))
                end
              end
          end

          def self.designation_element(text)
            name = ::Metanorma::Standoc::Document::Terms::TermNameElement.new
            ::Metanorma::Document::OrderedChildren.attach_text(name, text.to_s)
            expression = ::Metanorma::Standoc::Document::Terms::TermExpression.new(
              name: [name],
            )
            ISO::Terms::TermDesignation.new(expression: expression)
          end

          def self.attach_definition(term, definitions)
            definition = Array(definitions).first or return
            verbal = ISO::Terms::VerbalDefinition.from_xml(definition.content)
            attach(term, "definition",
                   ISO::Terms::TermDefinition.new(
                     id: "_#{Metanorma::Utils.random_uuid}",
                     verbal_definition: verbal,
                   ))
          end

          def self.attach_source(term, source)
            element = ISO::Terms::TermSource.new(
              status: source.status, type: source.type,
            )
            if (origin = source_origin(source.origin))
              attach(element, "origin", origin)
            end
            if (modification = source_modification(source.modification))
              attach(element, "modification", modification)
            end
            attach(term, "source", element)
          end

          def self.source_origin(citation)
            return nil unless citation

            ref = citation.ref
            origin = ::Metanorma::Document::Components::ReferenceElements::SourceOrigin.new(
              bibitemid: ref&.id, citeas: ref&.source, type: "inline",
            )
            if (locality = citation.locality)
              origin.locality_stack = [
                ::Metanorma::Document::Relaton::LocalityStack.new(
                  locality: [
                    ::Metanorma::Document::Relaton::BibItemLocality.new(
                      type: locality.type,
                      reference_from: locality.reference_from,
                      reference_to: locality.reference_to,
                    ),
                  ],
                ),
              ]
            end
            origin
          end

          def self.source_modification(content)
            return nil if content.nil? || content.empty?

            ::Metanorma::Document::Components::ReferenceElements::SourceModification.new(
              p: [::Metanorma::Document::Components::Paragraphs::ParagraphBlock.from_xml(content)],
            )
          end

          def self.attach(parent, element_name, child)
            ::Metanorma::Document::OrderedChildren.attach(parent, element_name, child)
          end
          private_class_method :attach
        end
      end
    end
  end
end
