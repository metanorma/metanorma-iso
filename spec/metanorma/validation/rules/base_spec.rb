require "spec_helper"

RSpec.describe Metanorma::Iso::Validation::Rules::Base do
  let(:concrete_subclass) do
    Class.new(described_class) do
      code "ISO_5"
    end
  end

  it "raises when a subclass forgets the code declaration" do
    subclass = Class.new(described_class)
    expect { subclass.new.code }.to raise_error(NotImplementedError)
  end

  describe "severity lookup from ISO_LOG_MESSAGES" do
    it "maps severity 2 to error" do
      klass = Class.new(described_class) { code "ISO_5" }
      expect(klass.new.severity).to eq("error") # ISO_5 severity is 2
    end

    it "maps severity 1 to warning" do
      klass = Class.new(described_class) { code "ISO_21" }
      expect(klass.new.severity).to eq("warning") # ISO_21 severity is 1
    end

    it "maps severity 0 to error (abort treated as error in Issue severity)" do
      klass = Class.new(described_class) { code "ISO_52" }
      expect(klass.new.severity).to eq("error") # ISO_52 severity is 0
    end
  end

  describe "#category" do
    it "looks up category from ISO_LOG_MESSAGES by code" do
      klass = Class.new(described_class) { code "ISO_5" }
      expect(klass.new.category).to eq("Document Attributes")
    end
  end

  describe "#check" do
    it "defaults to no findings" do
      expect(concrete_subclass.new.check(nil)).to eq([])
    end
  end

  describe "#applicable?" do
    it "defaults to true" do
      expect(concrete_subclass.new).to be_applicable(nil)
    end
  end

  # metanorma-pdfa#133: every finding must print "(ClassName#_...)" so
  # authors can locate the occurrence. Id-less nodes take the id of the
  # nearest id-bearing fallback (StyleRule passes the scanned paragraph:
  # standoc mints ids on <p>, never on <li>).
  describe "#model_location" do
    # model_location is private; the test subclass surfaces it publicly
    # rather than bypassing visibility with send.
    let(:rule) do
      Class.new(described_class) do
        code "ISO_5"

        def locate(node, *fallbacks)
          model_location(node, *fallbacks)
        end
      end.new
    end
    let(:paragraph) { Metanorma::Iso::Document::ParagraphBlock.new(id: "_p0") }
    let(:list_item) { Metanorma::Document::Components::Lists::ListItem.new }

    NODE_TYPES = {
      list_item: Metanorma::Document::Components::Lists::ListItem,
      paragraph: Metanorma::Iso::Document::ParagraphBlock,
      table_cell: Metanorma::Document::Components::Tables::ParagraphTableCell,
      note: Metanorma::Iso::Document::Blocks::NoteBlock,
      title: Metanorma::Document::Components::Inline::TitleWithAnnotationElement,
    }.freeze

    it "returns nil for a nil node" do
      expect(rule.locate(nil)).to be_nil
    end

    NODE_TYPES.each do |type, klass|
      label = klass.name.split("::").last

      it "prints \"#{label}#_x\" for a #{type} carrying an id" do
        expect(rule.locate(klass.new(id: "_x"))).to eq("#{label}#_x")
      end

      it "keeps the #{type}'s own id even when a fallback is offered" do
        expect(rule.locate(klass.new(id: "_x"), paragraph))
          .to eq("#{label}#_x")
      end

      it "falls back to the id-bearing paragraph for an id-less #{type}" do
        expect(rule.locate(klass.new, paragraph)).to eq("ParagraphBlock#_p0")
      end

      it "prints the bare class name for a #{type} with no id anywhere" do
        expect(rule.locate(klass.new, list_item)).to eq(label)
      end
    end

    it "takes the first id-bearing fallback when several are offered" do
      clause = Metanorma::Iso::Document::Sections::IsoClauseSection.new(id: "_c1")
      expect(rule.locate(list_item, nil, list_item, paragraph, clause))
        .to eq("ParagraphBlock#_p0")
    end
  end
end
