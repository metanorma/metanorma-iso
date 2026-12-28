# frozen_string_literal: true

require_relative "spec_helper"
require "uniword/validation/verify_orchestrator"

require "metanorma/iso/docx/custom_xml_items"

# The repository uses isodoc for IsoDoc in both lib and spec paths.
RSpec.describe Metanorma::Iso::Docx::CustomXmlItems, :aggregate_failures do # rubocop:disable RSpec/SpecFilePathFormat
  let(:xml) do
    minimal_iso_xml(<<~XML)
      <bibdata type="standard">
        <title language="en" type="title-intro">Widgets</title>
        <title language="en" type="title-main">Testing</title>
        <title language="en" type="title-part">Blue widgets</title>
        <contributor><role type="publisher"/><organization>
          <name>International Organization for Standardization</name>
          <abbreviation>ISO</abbreviation>
        </organization></contributor>
      </bibdata>
      <sections><clause id="scope"><fmt-title>Scope</fmt-title><p>Test.</p></clause></sections>
    XML
  end

  let(:output_dir) { Dir.mktmpdir }
  let(:output_path) { File.join(output_dir, "export.docx") }
  let(:path) do
    build_adapter.convert(xml, output_path)
    output_path
  end

  after { FileUtils.remove_entry(output_dir) }

  def part(zip, name)
    moxml_tree(zip.read(name), strict: true)
  end

  it "exports the OSD app and core properties" do
    Zip::File.open(path) { |zip| expect_app_and_core_properties(zip) }
  end

  def expect_app_and_core_properties(zip)
    app = part(zip, "docProps/app.xml")
    expect(app.root.element_children.to_h { |e| [e.name, e.text] })
      .to include("Application" => "Microsoft Office Word", "Template" => "Normal.dotm")

    core = part(zip, "docProps/core.xml")
    expect(core.at_xpath("//dc:creator", "dc" => "http://purl.org/dc/elements/1.1/").text)
      .to eq("ISO")
  end

  it "exports one store per OSD item kind with the Typefi namespace" do
    Zip::File.open(path) do |zip|
      items = zip.glob("customXml/item[0-9]*.xml").sort_by(&:name)
      expect_item_roots(items.map { |entry| part(zip, entry.name).root })
    end
  end

  def expect_item_roots(roots)
    expected_namespaces = {
      "properties" => "http://schemas.microsoft.com/office/2006/metadata/properties",
      "FormTemplates" => "http://schemas.microsoft.com/sharepoint/v3/contenttype/forms",
      "contentTypeSchema" => "http://schemas.microsoft.com/office/2006/metadata/contentType",
      "Sources" => "http://schemas.openxmlformats.org/officeDocument/2006/bibliography",
    }
    expect(roots.map { |root| [root.name, root.namespace.href] }).to eq(expected_namespaces.to_a)
    expect(roots.map { |root| root.namespaces.map(&:href) })
      .to all(include("http://www.typefi.com"))
    expect(roots[0].at_xpath("./documentManagement/t:_Flow_SignoffStatus",
                             "t" => "http://www.typefi.com")).not_to be_nil
    expect(roots[1].element_children.map(&:name)).to eq(%w[Display Edit New])
    expect(roots[2].element_children.map(&:name)).to eq(["schema"])
    expect(roots[3].element_children).to be_empty
  end

  it "exports a content type schema whose declarations are in the XSD namespace" do
    Zip::File.open(path) do |zip|
      schema = part(zip, "customXml/item3.xml").root.element_children.first
      nodes = schema.xpath(".//*")
      expect(nodes.map { |node| [node.name, node.namespace&.href] }).to eq(expected_schema_nodes)
    end
  end

  def expected_schema_nodes
    %w[element complexType sequence element].map { |name| [name, "http://www.w3.org/2001/XMLSchema"] }
  end

  it "wires the custom XML relationships and content types when exporting a model" do
    model = parse_model_with_ordering(Metanorma::Iso::Document::Root, xml)
    build_adapter.convert_model(model, output_path)
    Zip::File.open(output_path) { |zip| expect_item_wiring(zip) }
  end

  def expect_item_wiring(zip)
    expect(custom_xml_targets(zip)).to match_array((1..4).map { |n| "/customXml/item#{n}.xml" })
    expect((1..4).map { |index| check_item_properties(zip, index) }.uniq.size).to eq(4)
    expect(item_props_content_types(zip)).to match_array((1..4).map { |n| "/customXml/itemProps#{n}.xml" })
  end

  def item_props_content_types(zip)
    content_type = "application/vnd.openxmlformats-officedocument.customXmlProperties+xml"
    part(zip, "[Content_Types].xml").root.element_children.filter_map do |entry|
      entry["PartName"] if entry["ContentType"] == content_type
    end
  end

  def custom_xml_targets(zip)
    part(zip, "word/_rels/document.xml.rels").root.element_children
      .select { |rel| rel["Type"] == "http://schemas.openxmlformats.org/officeDocument/2006/relationships/customXml" }
      .map { |rel| rel["Target"] }
  end

  def check_item_properties(zip, index)
    rels = part(zip, "customXml/_rels/item#{index}.xml.rels").root.element_children
    expect(rels.size).to eq(1)
    expect(rels.first["Type"])
      .to eq("http://schemas.openxmlformats.org/officeDocument/2006/relationships/customXmlProps")
    expect(rels.first["Target"]).to eq("itemProps#{index}.xml")

    props = part(zip, "customXml/itemProps#{index}.xml")
    ns = { "ds" => "http://schemas.openxmlformats.org/officeDocument/2006/customXml" }
    expect(props.at_xpath("/ds:datastoreItem/ds:schemaRefs/ds:schemaRef[@ds:uri='http://www.typefi.com']", ns))
      .not_to be_nil
    id = props.root.attribute_with_ns("itemID", ns.fetch("ds")).value
    expect(id).to match(/\A\{[0-9A-F]{8}(?:-[0-9A-F]{4}){3}-[0-9A-F]{12}\}\z/)
    id
  end

  it "passes Uniword OOXML validation" do
    expect(validation_errors).to be_empty
  end

  def validation_errors
    report = Uniword::Validation::VerifyOrchestrator.new(xsd_validation: true).verify(path)
    report.all_errors.map { |issue| "#{issue.code}: #{issue.message}" }
  end
end
