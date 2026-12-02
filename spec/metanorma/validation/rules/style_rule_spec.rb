require "spec_helper"

# metanorma-pdfa#133: House Style warnings raised from list items printed
# "(ListItem)" with no XML id, because standoc mints the stable id on the
# <p> inside an <li> and never on the <li> itself, while the rule located
# the finding by its container. Every finding must now carry
# "(ClassName#_...)" — the container's id when it has one (unchanged
# output for clause/example/quote), else the scanned paragraph's own id.
RSpec.describe Metanorma::Iso::Validation::Rules::StyleRule do
  TRIGGER = "more / sections".freeze

  let(:state) { Metanorma::Iso::Validation::ConverterState.new(document: "spec") }
  let(:rule) { bare_slash_rule.new }

  # A concrete StyleRule using the shared findings_for_matches helper, the
  # path every regex-linting House Style rule takes.
  let(:bare_slash_rule) do
    Class.new(described_class) do
      code "ISO_73"

      def scan_text(node, text)
        findings_for_matches(node, text, /\b[a-z]+\s+\/\s+[a-z]+\b/, "found '%s'")
      end
    end
  end

  def context_with(body)
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="iso">
        <bibdata><docidentifier>ISO 1</docidentifier></bibdata>
        <sections>
          <clause id="_c1"><title>One</title>
            #{body}
          </clause>
        </sections>
      </metanorma>
    XML
    root = Metanorma::IsoDocument::Root.from_xml(xml)
    Metanorma::Iso::Validation::Context.new(root: root, log: nil,
                                            state: state, shared: nil)
  end

  def locations_for(body)
    rule.check(context_with(body)).map(&:location)
  end

  # (label => [container body, expected Issue#location per finding]). The
  # id rows are the shapes metanorma-standoc emits (stable "_<hash>" on
  # every <p>, none on <li>); the id-less row proves the label degrades
  # honestly instead of inventing an id.
  CASES = {
    "clause paragraph" => ["<p id=\"_p1\">#{TRIGGER}</p>", ["IsoClauseSection#_c1"]],
    "list item (peter's case)" =>
      ["<ul><li><p id=\"_p2\">#{TRIGGER}</p></li></ul>", ["ParagraphBlock#_p2"]],
    "ordered list item" =>
      ["<ol><li><p id=\"_p3\">#{TRIGGER}</p></li></ol>", ["ParagraphBlock#_p3"]],
    "list item inside a note" =>
      ["<note id=\"_n1\"><ul><li><p id=\"_p4\">#{TRIGGER}</p></li></ul></note>",
       ["ParagraphBlock#_p4"]],
    "nested list item" =>
      ["<ul><li><p>x</p><ul><li><p id=\"_p5\">#{TRIGGER}</p></li></ul></li></ul>",
       ["ParagraphBlock#_p5"]],
    "two paragraphs in one list item" =>
      ["<ul><li><p id=\"_pa\">#{TRIGGER}</p><p id=\"_pb\">#{TRIGGER}</p></li></ul>",
       %w(ParagraphBlock#_pa ParagraphBlock#_pb)],
    "example paragraph" =>
      ["<example id=\"_e1\"><p>#{TRIGGER}</p></example>", ["ExampleBlock#_e1"]],
    "quote paragraph" =>
      ["<quote id=\"_q1\"><p>#{TRIGGER}</p></quote>", ["QuoteBlock#_q1"]],
    "list item with no id anywhere" =>
      ["<ul><li><p>#{TRIGGER}</p></li></ul>", ["ListItem"]],
  }.freeze

  describe "finding locations" do
    CASES.each do |label, (body, expected)|
      it "locates a finding from a #{label} as #{expected.join(', ')}" do
        expect(locations_for(body)).to eq(expected)
      end
    end

    it "carries an XML id (\"ClassName#_...\") wherever one exists in the chain" do
      CASES.reject { |_, (_, expected)| expected.one?("ListItem") }.each do |label, (body, _)|
        expect(locations_for(body)).to all(match(/\A\w+#_\w+\z/)),
                                           "#{label}: expected an XML id"
      end
    end

    it "renders the id inside the log's location parentheses" do
      lines = []
      log = Metanorma::Utils::Log.new(Metanorma::Iso::Converter::ISO_LOG_MESSAGES)
      log.define_singleton_method(:warn) { |line| lines << line }
      issue = rule.check(context_with(CASES["list item (peter's case)"].first)).first
      log.add(issue.code, issue.location, params: [issue.message])

      expect(lines.first)
        .to eq("Punctuation: (ParagraphBlock#_p2): found 'more / sections'")
    end
  end

  describe "fallback scope" do
    it "is cleared after each scan so rules overriding #check never inherit one" do
      overriding = Class.new(described_class) do
        code "ISO_73"

        def check(_context)
          [build_warning(Metanorma::Document::Components::Lists::ListItem.new, "m"),
           build_warning(Metanorma::Document::Components::Lists::ListItem.new(id: "_li"), "m")]
        end
      end
      locations = overriding.new.check(nil).map(&:location)

      expect(locations).to eq(["ListItem", "ListItem#_li"])
    end
  end
end
