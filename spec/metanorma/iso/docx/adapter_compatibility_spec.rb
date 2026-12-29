# frozen_string_literal: true

require_relative "spec_helper"

RSpec.describe Metanorma::Iso::Docx::Adapter do
  let(:legacy_path) { File.join("isodoc", "iso", "docx") }
  let(:legacy) { IsoDoc::Iso.const_get(:Docx, false) }

  it "exposes the ISO adapter through the original entry point" do
    require legacy_path
    expect(legacy::Adapter).to equal(described_class)
  end

  it "keeps IEEE's adapter and style mapping available", :aggregate_failures do
    require File.join(legacy_path, "adapter")
    expect(legacy::Adapter).to equal(described_class)
    expect(IsoDoc::Iso.const_get(:DocxStyleMapping, false)).to equal(Metanorma::Iso::Docx::StyleMapping)
  end

  it "keeps the style mapping path GB's specs load available" do
    require "#{legacy_path}_style_mapping"
    expect(IsoDoc::Iso.const_get(:DocxStyleMapping, false)).to equal(Metanorma::Iso::Docx::StyleMapping)
  end

  it "keeps GB's renderer base available" do
    require File.join(legacy_path, "renderers", "base")
    expect(legacy::Renderers::Base).to equal(Metanorma::Iso::Docx::Renderers::Base)
  end
end
