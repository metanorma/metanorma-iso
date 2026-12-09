# frozen_string_literal: true

require_relative "spec_helper"

# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Iso::Sts::Validator do
  let(:rule_id) { "iso-gdg-4.4.2-5" }
  let(:doc) do
    Nokogiri::XML(File.read(File.join(__dir__, "golden/dis.sts.xml")))
  end
  let(:std) { doc.at_xpath("//ref[@id='ISO16634']/std") }
  let(:source) do
    File.read(File.join(__dir__, "../fixtures/iso/is/document-en.dis.presentation.xml"))
  end
  let(:bibitem) do
    Nokogiri::XML(source).remove_namespaces!
      .at_xpath("//bibitem[@id='ISO16634']")
  end

  def findings(xml)
    described_class.new.validate(xml).errors
      .select { |error| error.rule_id == rule_id }
  end

  it "accepts the DIS sample's unpublished reference without a URN", :aggregate_failures do
    expect(bibitem.at_xpath("./note[@type='Unpublished-Status']").text)
      .to include("Under preparation")
    expect(findings(Metanorma::Iso::Sts.convert(source))).to be_empty
  end

  it "accepts the undated dash-year reference in the DIS golden", :aggregate_failures do
    expect(std.at_xpath("./std-id")).to be_nil
    expect(findings(doc.to_xml)).to be_empty
  end

  it "still requires a URN for a published dated reference" do
    std["type"] = "dated"
    std.at_xpath("./std-ref")["type"] = "dated"
    std.at_xpath("./std-ref").content = "ISO 16634:2016"
    expect(findings(doc.to_xml).map(&:message).join).to include("<std-id")
  end

  it "still requires a URN for a published undated reference" do
    std.at_xpath("./std-ref").content = "ISO 16634"
    expect(findings(doc.to_xml).map(&:message).join).to include("<std-id")
  end

  it "does not exempt a dash-year reference marked dated" do
    std.at_xpath("./std-ref")["type"] = "dated"
    expect(findings(doc.to_xml).map(&:message).join).to include("<std-id")
  end

  it "still requires the unpublished reference's std-ref" do
    std.at_xpath("./std-ref").remove
    expect(findings(doc.to_xml).map(&:message).join).to include("<std-ref>")
  end

  it "still requires the unpublished reference's title" do
    std.at_xpath("./title").remove
    expect(findings(doc.to_xml).map(&:message).join).to include("<title>")
  end
end
