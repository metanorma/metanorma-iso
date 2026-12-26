# frozen_string_literal: true

require "bundler/setup"
require "rspec/matchers"
require "metanorma/iso/document"
require_relative "../support/roundtrip_helper"
require_relative "../support/shared_roundtrip_examples"

RSpec.describe "Title round-trip" do
  let(:xml) { File.read("spec/fixtures/iso/is/document-en.xml") }
  let(:doc) { Metanorma::Iso::Document::Root.from_xml(xml) }
  let(:bibdata) { doc.bibdata }

  it "parses the bibliographic record as a Relaton ISO item" do
    expect(bibdata).to be_a(Relaton::Iso::ItemData)
  end

  it "parses title items" do
    expect(bibdata.title).not_to be_empty
    expect(bibdata.title.map(&:type)).to include("main", "title-intro", "title-main")
  end

  it "finds the English titles" do
    expect(bibdata.title("en")).not_to be_empty
  end
end
