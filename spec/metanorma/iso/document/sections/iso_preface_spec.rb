# frozen_string_literal: true

require "bundler/setup"
require "metanorma/iso/document"

RSpec.describe Metanorma::Iso::Document::Sections::IsoPreface do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/iso">
        <preface>
          <foreword id="f1" type="national-foreword"><title>National foreword</title></foreword>
          <foreword id="f2" type="regional-foreword"><title>Regional foreword</title></foreword>
          <foreword id="f3"><title>Foreword</title></foreword>
        </preface>
      </metanorma>
    XML
  end
  let(:preface) { Metanorma::Iso::Document::Root.from_xml(xml).preface }

  it "keeps every sibling foreword" do
    expect(preface.foreword.map(&:id)).to eq(%w[f1 f2 f3])
  end

  it "keeps the sibling forewords in the round trip" do
    expect(preface.to_xml.scan("<foreword").size).to eq(3)
  end
end
