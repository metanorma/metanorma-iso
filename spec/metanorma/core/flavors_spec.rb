# frozen_string_literal: true

require "spec_helper"
require "metanorma-core"

RSpec.describe Metanorma::Core::Flavors do
  it "registers the :iso flavor with the document HTML engine" do
    expect(described_class.engine_for(:iso, kind: :html_engine,
                                            override: nil)).to eq(:document)
  end

  context "with the collection surface (#info, #docid_prefix)" do
    # The collection renderer pins html_engine: :isodoc per call, so it gets
    # its converter from the metanorma gem, not from the :iso flavor entry.
    let(:collection_converter) do
      Metanorma::Core::Isodoc.create(:iso, lang: "en", script: "Latn",
                                           presxml: false,
                                           html_engine: :isodoc)
    end
    let(:iso_converter) do
      Metanorma::Iso::Presentation::XMLConvert.new({}).tap do |c|
        c.i18n_init("en", "Latn", nil, nil)
      end
    end

    [["ISO", "1234"], [nil, "ISO 1234"], ["IEC", "99"],
     ["DOI", "10.1/x"], ["metanorma", "X 1"],
     ["ISO", "ISO/IEC 1:2000"]].each do |prefix, docid|
      it "gives the same #docid_prefix for #{prefix.inspect}, #{docid}" do
        expect(collection_converter.docid_prefix(prefix, docid.dup))
          .to eq(iso_converter.docid_prefix(prefix, docid.dup))
      end
    end

    it "offers #info" do
      expect(collection_converter).to respond_to(:info)
    end
  end
end
