require "spec_helper"
require "kaleidl"

RSpec.describe Metanorma::Iso, ".label_style" do
  let(:path) do
    File.expand_path("../../../lib/metanorma/iso/label_style.lml", __dir__)
  end
  let(:instances) { Kaleidl.load_profile(path).to_h["instances"] }

  def props(name)
    instances.find { |i| i["name"] == name }["properties"]
  end

  it "loads the LabelStyle instance name" do
    expect(props("ISOIECLabelStyle")["name"]).to eq "ISO/IEC Label Style"
  end

  it "lists the clause and figure labellers in the style" do
    expect(props("ISOIECLabelStyle")["labellers"])
      .to include("id:clause_labeller", "id:figure_labeller")
  end

  it "defines the clause labeller type" do
    expect(props("ClauseLabeller")["type"]).to eq "clause"
  end

  it "defines the figure numbering pattern" do
    expect(props("FigureLabelTemplate")["pattern"]).to eq "{figure} %n"
  end
end
