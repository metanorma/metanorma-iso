# frozen_string_literal: true

require "moxml"

module Metanorma
  module Iso
    module Sts
      module Transformer
        # Index of requirement provision tables from the presentation
        # document (document.presentation.xml, produced by the same
        # compile). Every requirement that renders as a formal table
        # carries an <fmt-provision> wrapper around its fully-rendered
        # <table>; the wrapper sits inside the requirement element, whose
        # +anchor+ identifies the requirement on both the semantic and the
        # presentation tree.
        #
        # Two sources, one shape: when the converted document IS the
        # presentation document, the typed Root already carries every
        # FmtProvision (read through {from_model} — no XML string is
        # touched); when the presentation XML is a sibling file handed over
        # as text, {from_xml} scans it with a streaming Moxml::Reader pass
        # (never a DOM of the multi-megabyte file) and parses only the
        # provision <table> fragments as typed TableBlocks. Keyed by
        # requirement anchor; RequirementTransformer looks its table up by
        # +requirement.anchor+.
        class ProvisionIndex < Metanorma::Document::Sts::Transformer::ProvisionIndex
          REQ_ELEMENTS = %w[requirement recommendation permission].freeze

          def initialize(tables)
            @tables = tables
          end

          # Typed TableBlock for +anchor+, or nil when the presentation
          # XML is unavailable or the requirement carries no provision.
          def table_for(anchor)
            @tables[anchor]
          end

          def size
            @tables.size
          end

          class << self
            # Build from the typed presentation document: every
            # requirement-like block's FmtProvision tables, keyed by the
            # block's own anchor (a nested requirement's provision is keyed
            # by the nested anchor). Empty for a semantic document (no
            # rendered provisions) — the caller then falls back to the
            # sibling presentation XML.
            def from_model(root)
              tables = {}
              walk_model(root) do |node|
                next unless node.is_a?(Metanorma::Document::Components::Blocks::RequirementBase)
                next if node.anchor.to_s.empty?

                Array(node.fmt_provision).each do |provision|
                  table = Array(provision.table).first
                  tables[node.anchor] = table if table
                end
              end
              new(tables)
            end

            # Build from presentation XML text. Returns an empty index for
            # a nil/empty input (the standalone convert path, where no
            # presentation XML exists — requirements fall back to
            # synthesized tables).
            def from_xml(xml)
              return new({}) if xml.nil? || xml.empty?

              new(scan(xml))
            end

            private

            # Every model under +node+ in source order (the typed walker
            # hands back the collection items in parse order).
            def walk_model(node, &block)
              return unless node.is_a?(Lutaml::Model::Serializable)

              block.call(node)
              SourceOrder.entries(node).each { |_attr, child| walk_model(child, &block) }
            end

            # Single streaming pass: track the stack of requirement-like
            # elements (their +anchor+), capture each <fmt-provision>'s
            # outer XML, and parse it as a typed TableBlock under the
            # enclosing requirement's anchor.
            def scan(xml)
              tables = {}
              anchor_stack = []
              capture_anchor = nil
              capture_depth = 0

              reader = Moxml::Reader.new(xml)
              while reader.read
                if reader.element?
                  name = reader.name
                  if REQ_ELEMENTS.include?(name)
                    anchor = reader["anchor"]
                    anchor_stack.push(anchor) if anchor && !anchor.empty?
                  elsif name == "fmt-provision"
                    capture_anchor = current_anchor(anchor_stack)
                    capture_depth = reader.node_depth
                    table = parse_provision_table(reader.outer_xml)
                    tables[capture_anchor] = table if capture_anchor && table
                  end
                elsif reader.end_element?
                  name = reader.name
                  anchor_stack.pop if REQ_ELEMENTS.include?(name)
                  capture_anchor = nil if name == "fmt-provision"
                end
              end
              tables
            end

            def current_anchor(stack)
              stack.last
            end

            # The <fmt-provision> outer XML holds a single <table>; parse
            # it as the typed TableBlock (fmt-name, autonum, thead/tbody
            # rows with full inline content).
            def parse_provision_table(fragment)
              table_xml = fragment
                .sub(/\A<fmt-provision\b[^>]*>/, "")
                .sub(%r{</fmt-provision>\z}, "")
                .strip
              return nil unless table_xml.start_with?("<table")

              Metanorma::Document::Components::Tables::TableBlock.from_xml(table_xml)
            rescue StandardError
              nil
            end
          end
        end
      end
    end
  end
end
