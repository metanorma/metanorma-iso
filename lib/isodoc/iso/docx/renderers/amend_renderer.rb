# frozen_string_literal: true

require "metanorma/document"
# Resolves to the canonical copy in lib/metanorma/iso/document.rb (this gem's
# lib precedes metanorma-document's lib in $LOAD_PATH).
require "metanorma/iso/document"

module IsoDoc
  module Iso
    module Docx
      module Renderers
        # Renders an amend in either of its two forms.
        #
        # Presentation form (AmendPresentation, <semx element="amend">):
        # the description blocks, then the new content as a
        # <quote type="newcontent">. Its blocks carry the labels isodoc
        # computed ("NOTE 2", "Figure A.1 —", "Annex E (normative)"), so
        # it is the form rendered when present. The adapter drops the
        # semantic <amend> it duplicates before the parse.
        #
        # Semantic form (AmendBlock): description and new_content are
        # AmendContentBlock collections whose typed children (p, note,
        # ol, ul, dl) arrive in document order via element_order. Used
        # for XML that has no presentation form.
        #
        # Era C template uses:
        #   - BodyText style for description paragraphs (instructional
        #     text describing the change)
        #   - a3 (amend_newcontent) style for newcontent paragraphs
        #     (visually indented so reviewers can spot the replacement
        #     text)
        #
        # Zone dispatch via Context#with_amend + StyleResolver ensures
        # every paragraph inside the amend picks up the right style
        # without the renderer hardcoding style IDs.
        class AmendRenderer
          include Base

          def render(amend, doc)
            if amend.is_a?(Metanorma::Iso::Document::Blocks::AmendPresentation)
              render_presentation(amend, doc)
            else
              render_collection(amend, :description, doc)
              render_collection(amend, :new_content, doc)
            end
          end

          private

          # A semx for any other element carries nothing the clause
          # renders: skip it as the parse used to.
          def render_presentation(amend, doc)
            return unless amend.amend?

            each_ordered_element(amend) do |type, obj|
              next if type == :text

              if obj.is_a?(Metanorma::Iso::Document::Blocks::AmendNewContent)
                render_content_block(obj, doc, :newcontent)
              else
                @context.with_amend(:description) do
                  @walker.dispatch(obj, doc)
                end
              end
            end
          end

          def render_collection(amend, attribute_name, doc)
            return unless amend.class.attributes.key?(attribute_name)

            zone = amend_zone_for(attribute_name)
            Array(amend.public_send(attribute_name)).each do |block|
              render_content_block(block, doc, zone)
            end
          end

          def amend_zone_for(attribute_name)
            attribute_name == :new_content ? :newcontent : :description
          end

          def render_content_block(block, doc, zone)
            @context.with_amend(zone) do
              @walker.walk(block, doc)
            end
          end
        end
      end
    end
  end
end
