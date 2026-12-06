# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Iso::Validation::WalkCache do
  def context_with(xml)
    root = Metanorma::IsoDocument::Root.from_xml(xml)
    Metanorma::Iso::Validation::Context.new(root: root, log: nil)
  end

  def doc_xml(body)
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="iso">
        <bibdata><docidentifier>ISO 1</docidentifier></bibdata>
        <sections>
          <clause id="c1"><title>One</title>
            #{body}
          </clause>
          <terms id="terms1">
            <title>Terms</title>
            <term id="t1">
              <preferred>Term</preferred>
              <definition><verbal-definition><p>study of cats</p></verbal-definition></definition>
            </term>
          </terms>
        </sections>
      </metanorma>
    XML
  end

  let(:xml) do
    doc_xml(<<~BODY.chomp)
      <p id="p1">plain prose with <em>emphasis</em></p>
      <p>see <xref target="c1">clause</xref></p>
    BODY
  end

  let(:context) { context_with(xml) }
  let(:cache) { context.walk_cache }
  let(:paragraph) { cache.paragraphs_with_parent(context.root).first.first }

  it "is created per Context" do
    expect(cache).to be_a(described_class)
  end

  it "creates a distinct cache per Context" do
    expect(context_with(xml).walk_cache).not_to equal(cache)
  end

  describe "#paragraphs_with_parent" do
    it "matches the shared walk order" do
      walked = []
      cache.each_paragraph_with_parent(context.root) do |p, parent|
        walked << [p, parent]
      end
      expect(cache.paragraphs_with_parent(context.root)).to eq(walked)
    end

    it "memoizes per root" do
      first = cache.paragraphs_with_parent(context.root)
      expect(cache.paragraphs_with_parent(context.root)).to equal(first)
    end

    it "freezes the memoized pair list" do
      expect(cache.paragraphs_with_parent(context.root)).to be_frozen
    end
  end

  describe "#text_of" do
    it "matches extract_text for the same node and strip set" do
      expected = cache.extract_text(paragraph, strip: %i(stem fmt_stem))
      expect(cache.text_of(paragraph, strip: %i(stem fmt_stem))).to eq(expected)
    end

    it "extracts attribute text when the attribute is not stripped" do
      expect(cache.text_of(paragraph, strip: [])).to include("emphasis")
    end

    it "excludes attribute text for a strip set naming it" do
      expect(cache.text_of(paragraph, strip: %i(em)))
        .not_to include("emphasis")
    end

    it "extracts under a later strip set independently of an earlier one" do
      cache.text_of(paragraph, strip: %i(em))
      expect(cache.text_of(paragraph, strip: %i(xref))).to include("emphasis")
    end

    it "leaves a later strip set's element out after an earlier extraction" do
      xref_paragraph = cache.paragraphs_with_parent(context.root)[1].first
      cache.text_of(xref_paragraph, strip: %i(em))
      expect(cache.text_of(xref_paragraph, strip: %i(xref))).not_to include("clause")
    end

    it "returns a fresh string per call" do
      text = cache.text_of(paragraph, strip: [])
      text << " MUTATED"
      expect(cache.text_of(paragraph, strip: [])).not_to include("MUTATED")
    end
  end

  describe "#child_index" do
    it "keys every node the shared walk reaches, in the order it reaches them" do
      walked = cache.each_instance_of(context.root, Lutaml::Model::Serializable).to_a
      expect(cache.child_index(context.root).keys.map(&:object_id)).to eq(walked.map(&:object_id))
    end

    it "carries each node's node-bearing values in attribute order" do
      paired = cache.child_index(context.root).flat_map do |node, children|
        children.zip(cache.child_values(node))
      end
      expect(paired.all? { |indexed, read| indexed.equal?(read) }).to be(true)
    end

    it "is memoized per root" do
      index = cache.child_index(context.root)
      expect(cache.child_index(context.root)).to equal(index)
    end

    it "freezes the index" do
      expect(cache.child_index(context.root)).to be_frozen
    end

    it "freezes every child list" do
      expect(cache.child_index(context.root).values).to all(be_frozen)
    end

    it "is empty for a nil root" do
      expect(cache.child_index(nil)).to be_empty
    end

    it "lists no node for a nil root through #nodes" do
      expect(cache.nodes(nil)).to be_empty
    end
  end

  describe "walks over the child index" do
    let(:index) { cache.child_index(context.root) }

    def object_pairs(pairs)
      pairs.map { |first, second| [first.object_id, second.object_id] }
    end

    def run_shared_walks(cache, root)
      cache.nodes(root)
      cache.instances_of(root, paragraph_class)
      cache.xrefs(root)
      cache.nodes_with_id_or_anchor(root)
      cache.paragraphs_with_parent(root)
      cache.each_node_with_id_or_anchor(root, cache.child_index(root)).to_a
    end

    it "reach the nodes the attribute-table walk reaches, in its order" do
      plain = cache.each_instance_of(context.root, Lutaml::Model::Serializable).to_a
      indexed = cache.each_instance_of(context.root, Lutaml::Model::Serializable, index).to_a
      expect(indexed.map(&:object_id)).to eq(plain.map(&:object_id))
    end

    it "yield the identity triples the attribute-table walk yields, in its order" do
      plain = cache.each_node_with_id_or_anchor(context.root).to_a
      indexed = cache.each_node_with_id_or_anchor(context.root, index).to_a
      expect(indexed.map { |node, id, anchor| [node.object_id, id, anchor] })
        .to eq(plain.map { |node, id, anchor| [node.object_id, id, anchor] })
    end

    it "yield the paragraph pairs the attribute-table walk yields, in its order" do
      plain = cache.each_paragraph_with_parent(context.root).to_a
      indexed = cache.each_paragraph_with_parent(context.root, [], index).to_a
      expect(object_pairs(indexed)).to eq(object_pairs(plain))
    end

    it "read each node's attribute tables once across the shared walks" do
      paragraph, = cache.each_paragraph_with_parent(context.root).first
      reads = count_reads(paragraph, :em)
      run_shared_walks(cache, context.root)
      expect(reads[0]).to eq(1)
    end

    context "with a skipped subtree" do
      let(:xml) do
        <<~XML
          <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="iso">
            <bibdata><docidentifier>ISO 1</docidentifier></bibdata>
            <sections>
              <clause id="c1"><title>One</title><p id="p1">first</p></clause>
              <clause id="c2"><title>Two</title><p id="p2">second</p></clause>
            </sections>
          </metanorma>
        XML
      end

      def skipped_clause
        context.root.sections.clause.first
      end

      it "keeps the subtree's paragraphs out of the attribute-table walk" do
        pairs = cache.each_paragraph_with_parent(context.root, [skipped_clause]).to_a
        expect(pairs.map { |paragraph, _| paragraph.id }).to eq(["p2"])
      end

      it "yields the pairs the attribute-table walk yields, in its order" do
        plain = cache.each_paragraph_with_parent(context.root, [skipped_clause]).to_a
        indexed = cache.each_paragraph_with_parent(context.root, [skipped_clause], index).to_a
        expect(object_pairs(indexed)).to eq(object_pairs(plain))
      end
    end
  end

  describe "#document_nodes" do
    def ordered(pairs)
      pairs.map { |node, ancestors| [node.object_id, ancestors.map(&:object_id)] }
    end

    def first_clause
      context.root.sections.clause.first
    end

    def run_ordered_readers(cache, root)
      cache.document_nodes(root)
      cache.document_paragraphs(root)
      cache.document_nodes_with_position(root)
    end

    it "lists the nodes the document-order walk yields, with their chains" do
      walked = cache.each_document_node(context.root).to_a
      expect(ordered(cache.document_nodes(context.root))).to eq(ordered(walked))
    end

    it "is memoized per root" do
      nodes = cache.document_nodes(context.root)
      expect(cache.document_nodes(context.root)).to equal(nodes)
    end

    it "freezes the list" do
      expect(cache.document_nodes(context.root)).to be_frozen
    end

    it "freezes every pair" do
      expect(cache.document_nodes(context.root)).to all(be_frozen)
    end

    it "freezes every ancestor chain, which the readers share" do
      expect(cache.document_nodes(context.root).map(&:last)).to all(be_frozen)
    end

    it "selects the paragraphs the paragraph walk yields" do
      walked = cache.each_document_paragraph(context.root).to_a
      expect(ordered(cache.document_paragraphs(context.root))).to eq(ordered(walked))
    end

    it "numbers the nodes as the positioned walk does" do
      walked = cache.each_document_node_with_position(context.root).to_a
      expect(cache.document_nodes_with_position(context.root).map(&:last))
        .to eq(walked.map(&:last))
    end

    it "carries the nodes and chains of the positioned walk" do
      walked = cache.each_document_node_with_position(context.root).to_a
      expect(ordered(cache.document_nodes_with_position(context.root))).to eq(ordered(walked))
    end

    it "walk the document once across the ordered readers" do
      one_walk = count_reads(first_clause, :paragraphs)
      cache.each_document_node(context.root).to_a
      readers = count_reads(first_clause, :paragraphs)
      run_ordered_readers(cache, context.root)
      expect(readers[0]).to eq(one_walk[0])
    end
  end

  describe "#xrefs" do
    it "collects every xref" do
      expect(cache.xrefs(context.root).size).to eq(1)
    end

    it "memoizes the xref list" do
      xrefs = cache.xrefs(context.root)
      expect(cache.xrefs(context.root)).to equal(xrefs)
    end

    it "freezes the xref list" do
      expect(cache.xrefs(context.root)).to be_frozen
    end
  end

  describe "#terms" do
    it "collects every term" do
      expect(cache.terms(context.root).size).to eq(1)
    end

    it "collects the term with its identifier" do
      expect(cache.terms(context.root).first.id).to eq("t1")
    end

    it "memoizes the term list" do
      terms = cache.terms(context.root)
      expect(cache.terms(context.root)).to equal(terms)
    end

    it "freezes the term list" do
      expect(cache.terms(context.root)).to be_frozen
    end
  end

  describe "#nodes and #instances_of" do
    it "lists the nodes in the shared breadth-first walk order" do
      walked = []
      cache.each_instance_of(context.root, Lutaml::Model::Serializable) { |n| walked << n }
      expect(cache.nodes(context.root)).to eq(walked)
    end

    it "yields the instances a rule's own walk yields, in its order" do
      walked = []
      cache.each_instance_of(context.root, paragraph_class) { |p| walked << p }
      expect(cache.instances_of(context.root, paragraph_class)).to eq(walked)
    end

    it "memoizes the node list" do
      nodes = cache.nodes(context.root)
      expect(cache.nodes(context.root)).to equal(nodes)
    end

    it "memoizes each class's instances as a frozen list" do
      instances = cache.instances_of(context.root, paragraph_class)
      expect(cache.instances_of(context.root, paragraph_class)).to equal(instances)
    end

    it "freezes the instance list" do
      expect(cache.instances_of(context.root, paragraph_class)).to be_frozen
    end
  end

  describe "#erefs" do
    it "yields the erefs the shared walk yields" do
      walked = []
      cache.each_eref(context.root) { |e| walked << e }
      expect(cache.erefs(context.root)).to eq(walked)
    end
  end

  describe "#nodes_with_id_or_anchor" do
    it "yields the un-narrowed walk's triples in its order" do
      walked = []
      cache.each_node_with_id_or_anchor(context.root) { |*triple| walked << triple }
      expect(cache.nodes_with_id_or_anchor(context.root)).to eq(walked)
    end

    it "carries every id in the document" do
      ids = cache.nodes_with_id_or_anchor(context.root).map { |_node, id, _anchor| id }
      expect(ids.compact).to include("c1", "p1")
    end
  end

  describe "#rule_walk" do
    it "memoizes a rule's own walk under its class" do
      first = cache.rule_walk(context.root, described_class) { [:own] }
      expect(cache.rule_walk(context.root, described_class) { [:other] }).to equal(first)
    end

    it "keeps another rule's walk apart" do
      cache.rule_walk(context.root, described_class) { [:own] }
      expect(cache.rule_walk(context.root, Class.new) { [:other] }).to eq([:other])
    end
  end

  describe "#stem_source and #stem_formula" do
    it "builds each of a stem's source and formula once" do
      expect(builds_per_call(Object.new)).to eq(source: 1, formula: 1)
    end
  end

  def paragraph_class
    Metanorma::Document::Components::Paragraphs::ParagraphBlock
  end

  # A one-slot counter on a real node: the attribute's reader counts
  # how often a walk reads it.
  def count_reads(node, name)
    reads = [0]
    node.define_singleton_method(name) do
      reads[0] += 1
      super()
    end
    reads
  end

  def builds_per_call(stem)
    calls = Hash.new(0)
    count = lambda do |name, value|
      calls[name] += 1
      value
    end
    2.times do
      cache.stem_source(stem) { count.call(:source, [:asciimath, "x"]) }
      cache.stem_formula(stem) { count.call(:formula, :formula) }
    end
    calls
  end
end
