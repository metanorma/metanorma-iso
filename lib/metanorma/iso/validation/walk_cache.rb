# frozen_string_literal: true

module Metanorma
  module Iso
    module Validation
      # Per-render memoization of document facts that several rules would
      # otherwise re-derive independently.
      #
      # One instance lives on {Context} for one validation run and dies with
      # it: every key is a node of that run's deserialized model, so the
      # caches cannot outlive the model they refer to. Memoization changes
      # where a fact is computed, never what the fact is: every accessor
      # wraps an unmodified {Rules::TreeTraversal} or {Rules::DocumentOrderWalk}
      # walk, or an extraction.
      #
      # Keys are compared BY IDENTITY ({Hash#compare_by_identity}). lutaml
      # models define value-based #eql?/#hash (ComparableModel), which
      # deep-walks the whole subtree — model nodes as ordinary Hash keys
      # would re-hash entire documents on every lookup. Identity keys are
      # O(1) and hold their nodes alive for the life of the cache, so node
      # identity is stable while the cache exists.
      #
      # Memoized facts (only what rules genuinely recompute per run):
      # - {#child_index}: the reachable graph, read once — every node with
      #   its node-bearing values. Each graph walk below traverses this
      #   relation; before it, every walk re-readed every node's attribute
      #   tables, and on a table-heavy document those reads were most of
      #   the model validator's remaining wall, once per walk;
      # - {#paragraphs_with_parent}: the (paragraph, immediate container)
      #   pairs that every text-linting rule re-walks;
      # - {#text_of}: extracted node text, per (node, strip) — style rules
      #   re-extract every paragraph's text once per rule;
      # - {#nodes}: every model node in walk order — the nodes of the
      #   child index, in the order the index reached them. The instance
      #   and identity lookups below select from it;
      # - {#instances_of}, {#xrefs}, {#erefs}: selections from {#nodes}, in
      #   shared-walk order;
      # - {#nodes_with_id_or_anchor}: the identity index the id and xref
      #   rules both read;
      # - {#document_nodes}, {#document_paragraphs},
      #   {#document_nodes_with_position}: the document-order walk and two
      #   selections from it. The abbreviation, term-source and
      #   asset-citation rules each ran that walk over the whole document —
      #   the abbreviation rule up to five times;
      # - {#terms}: every term, re-enumerated by the term rules;
      # - {#stem_source}, {#stem_formula}: a stem's stored math and its
      #   parsed plurimath formula, each read by both stem rules.
      #
      # Memoized strings are shared between consumers and MUST stay
      # read-only: {#text_of} hands out a fresh duplicate per call, so a
      # consumer cannot contaminate the cache or another rule. Cached
      # collections are frozen for the same reason.
      class WalkCache
        include Rules::TreeTraversal
        include Rules::DocumentOrderWalk

        def initialize
          @child_index = {}.compare_by_identity
          @node_order = {}.compare_by_identity
          @paragraph_pairs = {}.compare_by_identity
          @texts = Hash.new { |hash, node| hash[node] = {} }.compare_by_identity
          @terms = {}.compare_by_identity
          @instances = {}.compare_by_identity
          @id_or_anchor = {}.compare_by_identity
          @rule_walks = {}.compare_by_identity
          @document_nodes = {}.compare_by_identity
          @document_paragraphs = {}.compare_by_identity
          @document_positions = {}.compare_by_identity
          @stem_source = {}.compare_by_identity
          @stem_formula = {}.compare_by_identity
        end

        # The reachable graph under +root+, read once per run: every model
        # node the shared breadth-first walk reaches, keyed by identity to
        # its frozen node-bearing values ({Rules::TreeTraversal#child_values}
        # order). {#nodes} lists the same nodes in the order they were
        # reached.
        #
        # A rule's own walk takes the index too, so narrowing the descent
        # costs no attribute reads:
        #
        #   each_node_with_id_or_anchor(root, cache.child_index(root))
        #
        # @return [Hash] frozen, identity-keyed node → frozen child list
        def child_index(root)
          @child_index[root] ||= begin
            order = []
            index = {}.compare_by_identity
            breadth_first(root) do |node, queue|
              order << node
              children = child_values(node).freeze
              index[node] = children
              queue.concat(children)
            end
            @node_order[root] = order.freeze
            index.freeze
          end
        end

        # Every (paragraph, immediate container) pair in the document, in
        # TreeTraversal walk order — identical to the per-rule
        # #each_paragraph_with_parent traversal, computed once per run.
        #
        # @return [Array(Array(Node, Node))] frozen pair list
        def paragraphs_with_parent(root)
          @paragraph_pairs[root] ||= each_paragraph_with_parent(root, [], child_index(root)).to_a.freeze
        end

        # Extracted text content of +node+, memoized per (node, strip) pair.
        # +strip+ carries model attribute names whose subtree is excluded,
        # exactly as {Rules::TreeTraversal#extract_text} interprets it: the
        # result depends on the strip set, so it is part of the key.
        #
        # @return [String] a fresh, unfrozen duplicate per call
        def text_of(node, strip: [])
          (@texts[node][strip] ||= extract_text(node, strip: strip)).dup
        end

        # Every model node under +root+, in the shared breadth-first walk
        # order — the #each_instance_of traversal with the widest possible
        # class, computed once per run as the node order of {#child_index}.
        #
        # @return [Array] frozen node list
        def nodes(root)
          child_index(root)
          @node_order[root]
        end

        # Every instance of +klass+ under +root+, in the order the shared
        # #each_instance_of walk yields them: a selection from {#nodes}, so
        # asking for a class costs a scan, not a traversal.
        #
        # @return [Array] frozen instance list
        def instances_of(root, klass)
          per_root = (@instances[root] ||= {}.compare_by_identity)
          per_root[klass] ||= nodes(root).grep(klass).freeze
        end

        # Every inline xref element in the document, in TreeTraversal walk
        # order.
        #
        # @return [Array] frozen xref list
        def xrefs(root)
          instances_of(root, Metanorma::Document::Components::Inline::XrefElement)
        end

        # Every inline eref element in the document, in TreeTraversal walk
        # order.
        #
        # @return [Array] frozen eref list
        def erefs(root)
          instances_of(root, Metanorma::Document::Components::Inline::ErefElement)
        end

        # Every (node, id, anchor) the shared #each_node_with_id_or_anchor
        # walk yields with no subtree skipped — the identity index for
        # readers that do not narrow it. A rule that overrides
        # +skip_descendants?+ narrows the walk and memoizes its own
        # through {#rule_walk} instead of reading this list.
        #
        # @return [Array(Array(Node, String, String))] frozen triple list
        def nodes_with_id_or_anchor(root)
          @id_or_anchor[root] ||= each_node_with_id_or_anchor(root, child_index(root)).to_a.freeze
        end

        # A rule's own narrowed walk, built by the block once per run under
        # the rule class: UniqueIdRule skips render-mirror subtrees that
        # the shared walk visits, so its identity list is its own. The
        # block walks {#child_index}, so narrowing reads no attribute
        # tables.
        def rule_walk(root, rule_class)
          per_root = (@rule_walks[root] ||= {}.compare_by_identity)
          per_root[rule_class] ||= yield
        end

        # Every node of the document body in document order with its chain
        # of structural containers (nearest last), exactly as
        # #each_document_node yields the pairs, computed once per run.
        #
        # @return [Array(Array(Node, Array))] frozen pair list
        def document_nodes(root)
          @document_nodes[root] ||= begin
            pairs = each_document_node(root).to_a
            pairs.each do |pair|
              pair.last.freeze
              pair.freeze
            end
            pairs.freeze
          end
        end

        # The paragraph nodes among {#document_nodes}, with their chains —
        # what #each_document_paragraph yields.
        #
        # @return [Array(Array(Node, Array))] frozen pair list
        def document_paragraphs(root)
          @document_paragraphs[root] ||= document_nodes(root)
            .select { |node, _| node.is_a?(Rules::DocumentOrderWalk::PARAGRAPH_CLASS) }.freeze
        end

        # {#document_nodes} with each node's 1-based document position, as
        # #each_document_node_with_position yields the triples.
        #
        # @return [Array(Array(Node, Array, Integer))] frozen triple list
        def document_nodes_with_position(root)
          @document_positions[root] ||= document_nodes(root).each_with_index
            .map { |(node, ancestors), index| [node, ancestors, index + 1].freeze }.freeze
        end

        # Every term in the document (including nested subterms), in
        # TreeTraversal walk order.
        #
        # @return [Array] frozen term list
        def terms(root)
          @terms[root] ||= each_term(root).to_a.freeze
        end

        # The stem's stored math as [kind, payload] (see
        # Rules::StemMath#inspectable_math_source), resolved by the block
        # once per run; nil when the stem is ruled out without serializing.
        def stem_source(stem)
          @stem_source[stem] ||= yield
        end

        # The stem's parsed plurimath formula, built by the block once per
        # run: both stem rules read the same AST.
        def stem_formula(stem)
          @stem_formula[stem] ||= yield
        end
      end
    end
  end
end
