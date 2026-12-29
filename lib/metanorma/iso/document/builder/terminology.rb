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
        # TermSource) for serialization. The detailed block content is held
        # as the document models themselves in the concept's typed content
        # models.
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

          # A Glossarist detailed definition holding the document model's
          # definition blocks (the verbal definition).
          class Definition < ::Glossarist::DetailedDefinition
            attribute :verbal_definition, ISO::Terms::VerbalDefinition
          end

          # A Glossarist detailed definition holding a note to entry.
          class Note < ::Glossarist::DetailedDefinition
            attribute :note, ISO::Terms::TermNote
          end

          # A Glossarist detailed definition holding an example.
          class Example < ::Glossarist::DetailedDefinition
            attribute :example, ISO::Terms::TermExample
          end

          # A Glossarist concept source holding the modification as its
          # paragraph model.
          class Source < ::Glossarist::ConceptSource
            attribute :modification_p,
                      ::Metanorma::Document::Components::Paragraphs::ParagraphBlock
          end

          # A Glossarist concept for a term entry. +designations+ is the
          # entry's designations in source order as [status, name] pairs,
          # +definition+ the VerbalDefinition model, +notes+ the TermNote
          # models, +examples+ the TermExample models, +sources+ ConceptSource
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
              definition ? [Definition.new(verbal_definition: definition)] : []
            data.notes = notes.map { |note| Note.new(note: note) }
            data.examples = examples.map { |example| Example.new(example: example) }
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
            Source.new(
              status: status, type: type, origin: origin,
              modification_p: modification,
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
              model = note.respond_to?(:note) ? note.note : nil
              attach(term, "termnote", model) if model
            end
            Array(data.examples).each do |example|
              model = example.respond_to?(:example) ? example.example : nil
              attach(term, "termexample", model) if model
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
            verbal = definition.respond_to?(:verbal_definition) ? definition.verbal_definition : nil
            return unless verbal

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
            if (modification = source_modification(source))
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

          def self.source_modification(source)
            paragraph = source.respond_to?(:modification_p) ? source.modification_p : nil
            return nil unless paragraph

            ::Metanorma::Document::Components::ReferenceElements::SourceModification.new(
              p: [paragraph],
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
