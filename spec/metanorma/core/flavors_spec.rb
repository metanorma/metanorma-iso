# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Core::Flavors do
  it "resolves the :iso HTML engine to the legacy IsoDoc converter" do
    # The registry defaults html_engine to :document, and the document
    # engine does not implement the collection surface (#info,
    # #docid_prefix) that the legacy Metanorma::Collection::Renderer
    # calls on the flavor's resolved converter; without this pin every
    # :iso collection render raises NotImplementedError.
    expect(described_class.engine_for(:iso, kind: :html_engine,
                                            override: nil)).to eq(:isodoc)
  end
end
