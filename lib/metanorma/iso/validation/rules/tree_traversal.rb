# frozen_string_literal: true

require "set"

module Metanorma
  module Iso
    module Validation
      module Rules
        # Shared helpers for walking the IsoDocument tree. Mixed into Base
        # so every rule has access without inheriting implementation detail.
        #
        # Helpers are added incrementally as rule TODOs need them. Each
        # helper is a single responsibility (MECE): one kind of walk, one
        # kind of text extraction, etc.
        module TreeTraversal
          # Attribute names of +klass+ whose value can hold a model node —
          # the only attributes the node-discovery walks read. Scalars are
          # most of a model class's attributes and can never hold a
          # Serializable, so reading them per node was most of a walk's cost
          # on large documents (isodoc#869: the paragraph walk was ~61% of
          # the Ruby-visible wall of the ISO 10303-2 presentation pass).
          # Anything that is not a known scalar type stays in — unions,
          # references and the Serializable base — so every node reachable
          # through the walks today stays reachable. Memoized per class;
          # a class's attributes are fixed once it is loaded.
          WALKABLE_ATTRIBUTE_NAMES = {}.compare_by_identity

          SCALAR_ATTRIBUTE_TYPES = [
            Lutaml::Model::Type::Value, ::String, ::Symbol, ::Integer,
            ::Float, ::Hash, ::Date, ::Time, ::DateTime, ::TrueClass, ::FalseClass
          ].freeze

          def walkable_attribute_names(klass)
            WALKABLE_ATTRIBUTE_NAMES[klass] ||= klass.attributes.values
              .filter_map do |attr_def|
              type = attr_def.type
              next attr_def.name unless type.is_a?(Class)
              next if SCALAR_ATTRIBUTE_TYPES.any? { |scalar| type <= scalar }

              attr_def.name
            rescue Lutaml::Model::UnknownTypeError
              attr_def.name
            end.freeze
          end

          # Yield every subdivision of every contributor whose role description
          # matches +role_text+, along with the subdivision's @type.
          # Skips contributors without an organization or subdivisions.
          def each_contributor_subdivision(bibdata, role_text)
            return enum_for(__method__, bibdata, role_text) unless block_given?

            Array(bibdata&.contributor).each do |contributor|
              next unless contributor_has_role?(contributor, role_text)
              next unless contributor.organization

              Array(contributor.organization.subdivision).each do |subdivision|
                yield(subdivision, subdivision.type) if subdivision.type
              end
            end
          end

          # Recursively yield every term in the document. A terms section
          # contains a +term+ collection (IsoTerm); each IsoTerm can also
          # contain nested +term+ (related terms).
          def each_term(root)
            return enum_for(__method__, root) unless block_given?

            sections = root&.sections or return
            # sections.terms is an Array when the document carries multiple
            # terms clauses (vocabulary corpora carry one per concept).
            Array(sections.terms).each do |terms_section|
              visit_terms_section(terms_section) { |term| yield(term) }
            end
            visit_clause_subtree_for_terms(sections.clause) { |t| yield(t) }
          end

          # Yield every clause (recursive) under root.sections.
          def each_clause(root)
            return enum_for(__method__, root) unless block_given?

            sections = root&.sections or return
            walk_clauses(sections) { |clause| yield(clause) }
          end

          # Yield every definitions section in the document along with its
          # parent container symbol (:sections or :annex). Used by ISO_25
          # (count), ISO_26 (content), ISO_27 (vocab-annex) rules.
          def each_definitions_section(root)
            return enum_for(__method__, root) unless block_given?

            sections = root&.sections
            visit_definitions_in(sections, :sections) { |d, p| yield(d, p) } if sections
            Array(root.annex).each do |annex|
              visit_definitions_in(annex, :annex) { |d, p| yield(d, p) }
            end
          end

          # Yield every terms section in the document (top-level sections/terms
          # plus any clause containing a terms sub-section). Used by ISO_44/45
          # (vocab terms titles).
          def each_terms_section(root)
            return enum_for(__method__, root) unless block_given?

            sections = root&.sections or return
            Array(sections.terms).each { |terms_section| yield(terms_section) }
            visit_clauses_for_terms(sections.clause) { |t| yield(t) }
          end

          # Concatenate the text content of a model node, with optional
          # child element types stripped. Used by style rules to reproduce
          # the existing extract_text() behavior without Nokogiri.
          def extract_text(node, strip: [])
            return "" if node.nil?
            return node if node.is_a?(String)

            unless node.is_a?(Lutaml::Model::Serializable)
              # unknown node type may cause error when calling `.to_s`
              return node.to_s if node.respond_to?(:to_s)
              return ""
            end

            stripped_types = strip.to_set
            parts = []
            walk_text(node, stripped_types, parts)
            parts.join
          end

          # The node's final OWN text run: the trailing text the reader
          # actually reads at the end of the node. Own = the node's
          # mixed-content text collection, delegating through the final
          # paragraph container when the node holds no direct text.
          # Markup internals are never traversed: footnote text, eref
          # locality digits, and link targets are not the trailing
          # character the reader sees.
          #
          #   metanorma/metanorma-pdfa#118: "ICC.1 specifications" must
          #   never read as a period-terminated definition, and a
          #   paragraph ending in an eref must yield its trailing colon,
          #   not the locality reference digits.
          #
          # Returns nil when the node carries no own text.
          def last_own_text(node)
            return nil if node.nil?
            return node if node.is_a?(String)
            return nil unless node.is_a?(Lutaml::Model::Serializable)

            runs = node.respond_to?(:text) ? Array(node.text) : []
            runs = runs.compact.reject { |run| run.strip.empty? }
            return runs.last unless runs.empty?

            return nil unless node.respond_to?(:p)

            last_own_text(Array(node.p).last)
          end

          # Find the first docidentifier with the given +type+ on the
          # document's bibdata. Returns nil when absent.
          def find_docidentifier(bibdata, type)
            return nil unless bibdata
            return nil unless bibdata.class.method_defined?(:docidentifier)

            Array(bibdata.docidentifier).find { |id| id.type == type }
          end

          # Yield every organization that has a "publisher" role on the
          # bibliographic item. Used by publisher-identity checks
          # (ISO_42, ISO_16).
          def each_publisher_organization(bibitem)
            return enum_for(__method__, bibitem) unless block_given?
            return unless bibitem
            return unless bibitem.class.method_defined?(:contributor)

            Array(bibitem.contributor).each do |contributor|
              next unless publisher_role?(contributor)
              next unless contributor.organization

              yield(contributor.organization)
            end
          end

          ISO_ABBR = "ISO".freeze
          IEC_ABBR = "IEC".freeze
          ISO_NAME = "International Organization for Standardization".freeze
          IEC_NAME = "International Electrotechnical Commission".freeze

          def iso_iec_publisher?(bibitem)
            each_publisher_organization(bibitem).any? do |org|
              org.abbreviation.to_s == ISO_ABBR ||
                org.abbreviation.to_s == IEC_ABBR ||
                organization_name_text(org) == ISO_NAME ||
                organization_name_text(org) == IEC_NAME
            end
          end

          def iec_publisher?(bibitem)
            each_publisher_organization(bibitem).any? do |org|
              organization_abbreviation_text(org) == IEC_ABBR ||
                organization_name_text(org) == IEC_NAME
            end
          end

          def organization_abbreviation_text(org)
            return "" unless org.class.method_defined?(:abbreviation)

            abbr = org.abbreviation
            abbr.nil? ? "" : text_of(abbr).strip
          end

          def organization_name_text(org)
            names = Array(org.name) if org.class.method_defined?(:name)
            return "" if Array(names).empty?

            text_of(Array(names).first)
          end

          # Walk every model node that has an :id or :anchor attribute,
          # yielding (node, id, anchor). Used by UniqueIdRule to detect
          # duplicates and populate SharedState for xref rules. Walker is
          # breadth-first over the typed attribute graph; a visited-set
          # prevents infinite loops on cyclic references.
          #
          # +children+ is a per-run child index (WalkCache#child_index):
          # with one the walk follows the index and reads no attribute
          # table; without one it reads each node's own values.
          def each_node_with_id_or_anchor(root, children = nil)
            return enum_for(__method__, root, children) unless block_given?

            breadth_first(root) do |node, queue|
              if has_id_or_anchor?(node)
                yield(node, read_id_attr(node), read_anchor_attr(node))
              end
              enqueue_children(node, queue, children) unless skip_descendants?(node)
            end
          end

          # Subtrees whose descendants must not be walked at all: the node
          # itself stays visible to the walk, but everything under it is a
          # non-identity mirror of content reached elsewhere. Override in
          # rules that mirror content sections.
          def skip_descendants?(node)
            false
          end

          def has_id_or_anchor?(node)
            (node.class.method_defined?(:id) && !read_id_attr(node).nil?) ||
              (node.class.method_defined?(:anchor) && !read_anchor_attr(node).nil?)
          end

          def read_id_attr(node)
            return nil unless node.class.method_defined?(:id)

            value = node.id
            return nil if value.nil? || value.to_s.empty?

            value.to_s
          end

          def read_anchor_attr(node)
            return nil unless node.class.method_defined?(:anchor)

            value = node.anchor
            return nil if value.nil? || value.to_s.empty?

            value.to_s
          end

          # Breadth-first driver of the graph walks: yields every model node
          # reachable from +root+ exactly once, in first-discovery order,
          # with the walk's own queue. The block enqueues the node's
          # children itself, so each walk keeps its narrowing rule; the
          # visited-set prevents infinite loops on cyclic references.
          def breadth_first(root)
            visited = Set.new
            queue = [root].compact
            until queue.empty?
              node = queue.shift
              next unless node.is_a?(Lutaml::Model::Serializable)
              next if visited.include?(node.object_id)

              visited << node.object_id
              yield(node, queue)
            end
          end

          def enqueue_children(node, queue, children = nil)
            child_values(node, children).each { |child| queue << child }
          end

          # The node-bearing values of +node+: every value held by a
          # node-bearing attribute, in attribute order and — for a
          # collection — in element order. This is the child relation all
          # the graph walks follow.
          #
          # +children+ is a per-run child index (WalkCache#child_index)
          # keyed by node: with one the values come from the index and the
          # node's attribute tables stay unread.
          def child_values(node, children = nil)
            return children[node] if children

            values = []
            walkable_attribute_names(node.class).each do |name|
              value = node.public_send(name)
              case value
              when Array
                value.each { |v| values << v if v.is_a?(Lutaml::Model::Serializable) }
              when Lutaml::Model::Serializable
                values << value
              end
            end
            values
          end

          # Walk every paragraph-bearing block in the document, yielding
          # (paragraph_block, parent_node). Used by style rules that lint
          # text content (TODOs 28, 29).
          def each_paragraph(root)
            return enum_for(__method__, root) unless block_given?

            visited = Set.new
            walk_paragraph_holder(root, visited, nil) { |p, parent| yield(p, parent) }
          end

          def walk_paragraph_holder(node, visited, parent, &block)
            return unless node
            return unless node.is_a?(Lutaml::Model::Serializable)
            return if visited.include?(node.object_id)

            visited << node.object_id

            yield_paragraphs_of(node, parent, &block)

            walkable_attribute_names(node.class).each do |name|
              walk_paragraph_children(node.public_send(name), visited, node, &block)
            end
          end

          def yield_paragraphs_of(node, parent)
            return unless node.class.method_defined?(:paragraphs)

            Array(node.paragraphs).each { |p| yield(p, parent) }
          end

          def walk_paragraph_children(value, visited, parent, &block)
            case value
            when Array
              value.each do |v|
                next unless v.is_a?(Lutaml::Model::Serializable)
                walk_paragraph_holder(v, visited, parent, &block)
              end
            when Lutaml::Model::Serializable
              walk_paragraph_holder(value, visited, parent, &block)
            end
          end

          # Walk every instance of a given model class anywhere in the tree.
          # Yields each match. Used for inline elements (xref, eref, concept)
          # that may appear inside any text-bearing block. BFS with visited-set.
          def each_instance_of(root, klass, children = nil)
            return enum_for(__method__, root, klass, children) unless block_given?

            breadth_first(root) do |node, queue|
              yield(node) if node.is_a?(klass)
              enqueue_children(node, queue, children)
            end
          end

          def each_xref(root, &block)
            each_instance_of(root, Metanorma::Document::Components::Inline::XrefElement, &block)
          end

          def each_eref(root, &block)
            each_instance_of(root, Metanorma::Document::Components::Inline::ErefElement, &block)
          end

          # Walk every paragraph and yield (paragraph, parent_container).
          # Used by rules that need paragraph-level access (TODOs 24, 26, 29).
          #
          # +skip_subtrees+ takes model nodes whose entire subtree is
          # excluded from the walk — e.g. the flavor-injected document
          # boilerplate, which is publisher boilerplate rather than
          # author prose (metanorma/metanorma-pdfa#118).
          #
          # +children+ is a per-run child index (WalkCache#child_index),
          # as in #each_node_with_id_or_anchor.
          def each_paragraph_with_parent(root, skip_subtrees = [], children = nil)
            return enum_for(__method__, root, skip_subtrees, children) unless block_given?

            visited = Set.new
            skip = Array(skip_subtrees).filter_map(&:object_id).to_set
            walk_paragraph_with_parent(root, visited, nil, skip, children) do |p, parent|
              yield(p, parent)
            end
          end

          def walk_paragraph_with_parent(node, visited, parent, skip = nil, children = nil, &block)
            return unless node
            return unless node.is_a?(Lutaml::Model::Serializable)
            return if visited.include?(node.object_id)
            return if skip&.include?(node.object_id)

            visited << node.object_id

            yield_paragraphs(node, parent, &block)

            child_values(node, children).each do |child|
              walk_paragraph_with_parent(child, visited, node, skip, children, &block)
            end
          end

          # For a node that declares :paragraphs, yield each paragraph
          # with the IMMEDIATE CONTAINER (the node itself) as parent —
          # not the recursive walker's parent. This lets downstream
          # rules classify paragraphs by their containing clause type.
          def yield_paragraphs(node, _recursive_parent)
            return unless node.class.method_defined?(:paragraphs)

            Array(node.paragraphs).each { |p| yield(p, node) }
          end

          # For a given paragraph, iterate its inline children (mixed content)
          # in document order. Yields (item, preceding_text) where preceding_text
          # is the concatenated text content immediately before this item.
          # Used by rules that need preceding-sibling text (TODO 24, 26, 27).
          def each_inline_with_preceding_text(paragraph)
            return enum_for(__method__, paragraph) unless block_given?

            return unless paragraph.is_a?(Lutaml::Model::Serializable)

            accumulated_text = +""
            paragraph.each_mixed_content do |item|
              if item.is_a?(String)
                accumulated_text << item
                next
              end

              yield(item, accumulated_text.dup)
              accumulated_text.clear
            end
          end

          # Ruby attribute names of +klass+ whose values {#walk_text} reads
          # under +stripped_types+: the declared attributes minus the
          # metadata and the stripped ones, in declaration order. Memoized
          # per class and strip set: an extraction visits every node of a
          # subtree, and a MathML class declares around 280 attributes,
          # nearly all of them empty on any one node.
          TEXT_ATTRIBUTE_NAMES = {}.compare_by_identity

          # Serialization-only mirrors: carried by the JSON mapping, never
          # by XML. json_content duplicates the element's text content,
          # json_type names its type; walk_text skips both.
          SERIALIZATION_ATTRIBUTE_NAMES = %i(json_type json_content).to_set.freeze

          private

          def contributor_has_role?(contributor, role_text)
            roles = Array(contributor.role)
            roles.any? { |role| role_matches?(role, role_text) }
          end

          # A Relaton contributor role names its kind in its description
          # entries (Relaton::Bib::LocalizedMarkedUpString, text in +content+).
          def role_matches?(role, expected)
            Array(role.description).any? { |d| text_of(d) == expected }
          end

          # Extracts a single string from a role description value: its
          # +content+ string, or the text runs of a formatted value. Strings
          # pass through unchanged.
          def text_of(value)
            return value.to_s unless value.is_a?(Lutaml::Model::Serializable)

            content = content_of(value)
            return content.to_s.strip unless content.nil?

            values = array_value_of(value)
            return values.join.strip unless values.nil?

            extract_text(value).strip
          end

          # The +content+ string of a Serializable that carries one (without
          # using respond_to?). Returns nil if the attribute is absent.
          def content_of(node)
            return nil unless node.class.method_defined?(:content)

            content = node.content
            content.is_a?(String) ? content : nil
          end

          # Read a Serializable's +value+ attribute if it has one (without
          # using respond_to?). Returns nil if the attribute is absent.
          def array_value_of(node)
            return nil unless node.class.method_defined?(:value)

            Array(node.value).map(&:to_s)
          end

          def visit_terms_section(terms_section)
            return unless terms_section

            Array(terms_section.term).each { |t| yield_subterms(t) { |term| yield(term) } }
          end

          def yield_subterms(term)
            yield(term)
            Array(term.term).each { |sub| yield_subterms(sub) { |t| yield(t) } }
          end

          def visit_clause_subtree_for_terms(clause_node)
            Array(clause_node).each do |clause|
              visit_terms_section(clause) { |t| yield(t) } if clause.is_a?(Metanorma::Iso::Document::Sections::IsoTermsSection)
              visit_clause_subtree_for_terms(clause.clause) { |t| yield(t) } if clause.class.method_defined?(:clause)
            end
          end

          def walk_clauses(node, &block)
            return unless node

            Array(node.clause).each do |clause|
              yield(clause)
              walk_clauses(clause, &block)
            end
          end

          # Ruby attribute names of +klass+ whose values are metadata,
          # not document text. Memoized: walk_text runs for every node
          # of a walk. Two exclusion sources:
          #
          # 1. every attribute the class maps as an XML attribute. XML
          #    attributes are metadata by construction: generated
          #    identifiers (uuid-shaped ids otherwise flow into every
          #    text-scanning rule, where the date-duration patterns match
          #    their middle segments -- metanorma/metanorma-pdfa#115),
          #    alignment, display order, and so on. A name mapped as XML
          #    element or text content instead carries document text and
          #    is kept: DocumentIdentifier maps +id+ as content
          #    (<docidentifier>ISO 17301</docidentifier>), and
          #    BibliographicItem maps +type+ as an element, so the
          #    bibitem-extracting rules keep seeing that text;
          # 2. SERIALIZATION_ATTRIBUTE_NAMES.
          #
          # A class with no XML mapping of its own keeps the legacy
          # behavior: only source 2 applies.
          def metadata_attribute_names(klass)
            @metadata_attribute_names ||= {}
            @metadata_attribute_names[klass] ||= begin
              names = xml_metadata_attribute_names(klass)
              names + SERIALIZATION_ATTRIBUTE_NAMES
            end
          end

          def xml_metadata_attribute_names(klass)
            return Set.new unless klass.respond_to?(:mappings_for)

            xml = klass.mappings_for(:xml)
            return Set.new unless xml

            xml.mapping_attributes_hash.values.filter_map(&:to).to_set(&:to_sym)
          rescue StandardError
            Set.new
          end

          def text_attribute_names(klass, stripped_types)
            per_strip = (TEXT_ATTRIBUTE_NAMES[klass] ||= {})
            per_strip[stripped_types] ||= klass.attributes.values.filter_map do |attr_def|
              name = attr_def.name.to_sym
              next if stripped_types.include?(name)
              next if metadata_attribute_names(klass).include?(name)

              attr_def.name
            end.freeze
          end

          def walk_text(node, stripped_types, parts)
            return if node.nil?

            if node.is_a?(String)
              parts << node
              return
            end

            if node.is_a?(Lutaml::Model::Serializable)
              text_attribute_names(node.class, stripped_types).each do |name|
                value = node.public_send(name)
                walk_text_value(value, stripped_types, parts) unless value.nil?
              end
            else
              parts << node.to_s
            end
          end

          def walk_text_value(value, stripped_types, parts)
            case value
            when Array then value.each { |v| walk_text_value(v, stripped_types, parts) }
            when String then parts << value
            when Lutaml::Model::Serializable then walk_text(value, stripped_types, parts)
            else
              parts << value.to_s unless value.nil?
            end
          end

          def visit_definitions_in(holder, parent_symbol)
            return unless holder
            return unless holder.class.method_defined?(:definitions)

            Array(holder.definitions).each do |d|
              yield(d, parent_symbol)
              Array(d.definitions).each { |sub| yield(sub, parent_symbol) }
            end
          end

          def visit_clauses_for_terms(clauses)
            Array(clauses).each do |clause|
              if clause.class.method_defined?(:terms) && clause.terms
                Array(clause.terms).each { |terms_section| yield(terms_section) }
              end
              visit_clauses_for_terms(clause.clause) { |t| yield(t) } if clause.class.method_defined?(:clause)
            end
          end

          def publisher_role?(contributor)
            return false unless contributor.class.method_defined?(:role)

            Array(contributor.role).any? { |role| role.type == "publisher" }
          end
        end
      end
    end
  end
end
