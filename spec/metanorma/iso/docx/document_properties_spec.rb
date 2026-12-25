# frozen_string_literal: true

require_relative "spec_helper"
require "uniword/ooxml/custom_properties"

RSpec.describe "Metanorma::Iso::Docx::DocumentProperties", :aggregate_failures do
  let(:property_class) { Metanorma::Iso::Docx::DocumentProperties }

  def build_model(doctype:, stage: nil)
    status = stage && Relaton::Bib::Status.new(
      stage: Relaton::Bib::Status::Stage.new(content: stage.to_s),
    )
    ext = doctype && Relaton::Iso::Ext.new(
      doctype: Relaton::Iso::Doctype.new(content: doctype),
    )
    bibdata = Relaton::Iso::ItemData.new(
      type: "standard",
      docidentifier: [Relaton::Iso::Docidentifier.new(content: "ISO 1234", primary: true)],
      docnumber: "1234",
      status: status,
      ext: ext,
    )
    Metanorma::IsoDocument::Root.new(bibdata: bibdata, sections: Metanorma::Iso::Document::Sections::IsoSections.new)
  end

  def find_property(props, name)
    props.properties.find { |p| p.name == name }
  end

  [
    ["international-standard", "IS"],
    ["technical-specification", "TS"],
    ["technical-report", "TR"],
    ["publicly-available-specification", "PAS"],
    ["international-workshop-agreement", "IWA"],
    ["guide", "Guide"],
    ["amendment", "AMD"],
    ["technical-corrigendum", "COR"],
  ].each do |doctype, expected|
    it "abbreviates #{doctype} as #{expected} from YAML" do
      model = build_model(doctype: doctype)
      props = property_class.new(model).build
      expect(find_property(props, "ident-doc-type").value).to eq(expected)
    end
  end

  it "falls back to upcased doctype when not in YAML" do
    model = build_model(doctype: "exotic-flavor")
    props = property_class.new(model).build
    expect(find_property(props, "ident-doc-type").value).to eq("EXOTIC-FLAVOR")
  end

  it "omits ident-doc-type when no doctype present" do
    model = build_model(doctype: nil)
    props = property_class.new(model).build
    expect(find_property(props, "ident-doc-type")).to be_nil
  end

  # Stages are bucketed by decile. Stage 95 therefore maps to AMD, even
  # though the YAML preserves the unreachable 95 => COR entry.
  [
    [0, "PWI"],
    [10, "NP"],
    [20, "WD"],
    [30, "CD"],
    [40, "DIS"],
    [50, "FDIS"],
    [60, "IS"],
    [90, "AMD"],
    [95, "AMD"],
    [99, "AMD"],
  ].each do |stage, expected|
    it "abbreviates stage #{stage} as #{expected} from YAML" do
      model = build_model(doctype: "international-standard", stage: stage)
      props = property_class.new(model).build
      expect(find_property(props, "release-version").value).to eq(expected)
    end
  end

  it "falls back to IS when stage buckets to an unmapped decile" do
    # Stage 75 buckets to 70, which is not in the YAML, so we fall
    # back to the default "IS" abbreviation.
    model = build_model(doctype: "international-standard", stage: 75)
    props = property_class.new(model).build
    expect(find_property(props, "release-version").value).to eq("IS")
  end

  it "omits release-version when no stage present" do
    model = build_model(doctype: "international-standard")
    props = property_class.new(model).build
    expect(find_property(props, "release-version")).to be_nil
  end

  it "loads YAML data from DIS template by default" do
    model = build_model(doctype: "international-standard")
    props = property_class.new(model).build
    expect(find_property(props, "ident-doc-type").value).to eq("IS")
  end

  it "abbreviates stage and doctype from Simple template YAML" do
    model = build_model(doctype: "technical-specification", stage: 30)
    props = property_class.new(model, template: :simple).build

    expect(find_property(props, "release-version").value).to eq("CD")
    expect(find_property(props, "ident-doc-type").value).to eq("TS")
  end

  it "omits ident-doc-type when the extension carries no doctype" do
    model = build_model(doctype: "technical-report")
    model.bibdata.ext.doctype = nil
    props = property_class.new(model).build

    expect(find_property(props, "ident-doc-type")).to be_nil
  end

  { "fr" => "Tous droits réservés", "ja" => "All rights reserved" }.each do |lang, statement|
    it "words the copyright statement in #{lang}, or in English when the phrase is missing" do
      model = build_model(doctype: "technical-report")
      properties = property_class.new(model)
      allow(properties).to receive(:content_language).and_return(lang)

      expect(find_property(properties.build, "copyright-statement").value).to eq(statement)
    end
  end
end
