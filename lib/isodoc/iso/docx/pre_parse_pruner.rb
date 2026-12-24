# frozen_string_literal: true

module IsoDoc
  module Iso
    module Docx
      # Removes presentation metadata the adapter never reads from the root,
      # and semantic amends whose presentation form renders instead.
      module PreParsePruner
        ROOT_ONLY = %w[
          metanorma-extension
          localized-strings
          fmt-footnote-container
          termdocsource
        ].freeze
        # metanorma-extension: presentation configuration and CSS for other outputs.
        # localized-strings: labels have already been inserted in the rendered nodes.
        # fmt-footnote-container: DOCX emits footnotes from inline fn elements.
        # termdocsource: document-level source declarations belong to the semantic model.
        # Keep these names below the root. In particular, formulas consume
        # their own fmt-footnote-container.

        def self.prune(document)
          root = document.root
          return unless root

          namespace = root.namespace&.href
          root.element_children.each do |child|
            next unless child.namespace&.href == namespace

            child.unlink if ROOT_ONLY.include?(child.name)
          end
          prune_presented_amends(document)
        end

        # Presentation XML writes each amend twice: the semantic <amend>,
        # then <semx element="amend" source="amend id"> with the labels
        # isodoc computed. AmendRenderer renders the semx, so the
        # semantic twin is dropped. An amend without a semx stays.
        def self.prune_presented_amends(document)
          document.xpath("//*[local-name()='semx'][@element='amend']")
            .each do |semx|
              source = semx["source"]
              next unless source

              semx.parent&.element_children&.each do |sibling|
                next unless sibling.name == "amend" &&
                  [sibling["id"], sibling["semx-id"]].include?(source)

                sibling.unlink
              end
            end
        end
      end
    end
  end
end
