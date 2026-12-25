# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Iso::Ceradoc do
  let(:attributes) do
    {
      "docnumber" => "99999",
      "title-main-en" => "Guidelines for addressing climate change in standards",
      "doctype" => "guide",
      "docstage" => "50",
      "docsubstage" => "60",
      "iteration" => "2",
      "copyright-year" => "2020",
      "language" => "en",
      "technical-committee" => "Technical Management Board - groups",
      "secretariat" => "SAC",
      "library-ics" => "01.120",
      "mn-document-class" => "iso",
    }
  end

  it "builds the ISO bibdata element from document attributes" do
    bibdata = described_class.bibdata(attributes)

    expect(bibdata.name).to eq("bibdata")
    expect(bibdata.at_xpath(".//title[@type = 'title-main']").text)
      .to eq("Guidelines for addressing climate change in standards")
    expect(bibdata.at_xpath(".//docidentifier[@type = 'ISO']").text)
      .to eq("ISO FDGuide 99999.2:2020")
    expect(bibdata.at_xpath(".//status/stage").text).to eq("50")
    expect(bibdata.at_xpath(".//status/substage").text).to eq("60")
  end
end
