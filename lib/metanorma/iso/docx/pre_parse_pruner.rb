# frozen_string_literal: true

module Metanorma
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
        # semantic twin is dropped. An amend without a semx stays, and so
        # does one whose parent the model would not read the semx from.
        # Where the semx is read, the semantic twin must go, or it renders
        # a second time.
        def self.prune_presented_amends(document)
          document.xpath("//*[local-name()='semx'][@element='amend']")
            .each do |semx|
              source = semx["source"]
              parent = semx.parent
              next unless source && semx_readable_in?(parent)

              parent.element_children.each do |sibling|
                next unless sibling.name == "amend" &&
                  [sibling["id"], sibling["semx-id"]].include?(source)

                sibling.unlink
              end
            end
        end

        # Elements parsed as IsoClauseSection, the only model that maps
        # <semx element="amend">.
        ISO_CLAUSES = %w[clause appendix].freeze
        # Containers whose clause / appendix children are IsoClauseSection
        # (IsoSections, IsoAnnexSection, IsoPreface, IsoTermsSection; the
        # Standoc BibliographySection and Colophon declare ClauseSection,
        # which the ISO register substitutes with IsoClauseSection).
        ISO_CLAUSE_CONTAINERS = %w[sections annex preface terms bibliography colophon].freeze
        # Preface children IsoPreface parses as IsoClauseSection (or its
        # subclass IsoAbstractSection); their clause children are too.
        PREFACE_CLAUSES = %w[introduction abstract].freeze

        # True when +parent+ parses as IsoClauseSection: a clause reached
        # from an ISO container through clauses only, or a preface
        # introduction / abstract (or a clause under one). A clause inside
        # <newcontent> or any other block parses as another class.
        def self.semx_readable_in?(parent)
          return false unless element_named?(parent, ISO_CLAUSES + PREFACE_CLAUSES)

          node = parent
          node = node.parent while element_named?(node, ISO_CLAUSES)
          if element_named?(node, PREFACE_CLAUSES)
            element_named?(node.parent, %w[preface])
          else
            element_named?(node, ISO_CLAUSE_CONTAINERS)
          end
        end

        def self.element_named?(node, names)
          node&.element? && names.include?(node.name)
        end
      end
    end
  end
end
