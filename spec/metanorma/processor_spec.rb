require "spec_helper"
require "metanorma-core"
require "fileutils"
require "open3"
require "tmpdir"
require "tempfile"
require "zip"

RSpec.describe "Metanorma::Iso::Processor" do
  subject(:processor) do
    registry = Metanorma::Registry.instance
    registry.register(described_class)
    registry.find_processor(:iso)
  end

  # Keep the established spec path while identifying the concrete processor.
  let(:described_class) { Metanorma::Iso::Processor }
  let(:inputxml) do
    <<~INPUT
    <metanorma xmlns="http://riboseinc.com/isoxml" flavor="iso">
    <bibdata type="standard">
    <title language="en" format="text/plain" type="main">English</title>
    <title language="en" format="text/plain" type="title-main">English</title>
    <title language="fr" format="text/plain" type="main">French</title>
    <title language="fr" format="text/plain" type="title-main">French</title>
    <docidentifier type="ISO">ISO DIR 1</docidentifier><docidentifier type="iso-with-lang">ISO DIR 1(F)</docidentifier><docidentifier type="iso-reference">ISO DIR 1(F)</docidentifier>
    <docnumber>1</docnumber>
    <contributor>
    <role type="author"/>
    <organization>
    <name id="_">International Organization for Standardization</name>
    <abbreviation>ISO</abbreviation>
    </organization>
    </contributor>
    <contributor>
    <role type="publisher"/>
    <organization>
    <name id="_">International Organization for Standardization</name>
    <abbreviation>ISO</abbreviation>
    </organization>
    </contributor>
    <language>fr</language>
    <script>Latn</script>
    <status>
    <stage>60</stage>
    <substage>60</substage>
    </status>
    <copyright>
    <from>#{Time.now.year}</from>
    <owner>
    <organization>
    <name id="_">International Organization for Standardization</name>
    <abbreviation>ISO</abbreviation>
    </organization>
    </owner>
    </copyright>
    <ext>
    <doctype>directive</doctype>
    <subdoctype>vocabulary</subdoctype>
                <flavor>iso</flavor>
    <editorialgroup>
    <technical-committee/>
    <subcommittee/>
    <workgroup/>
    </editorialgroup>
    <structuredidentifier>
    <project-number>ISO 1</project-number>
    </structuredidentifier>
    <stagename>International standard</stagename>
    </ext>
    </bibdata>
    <boilerplate>
      <copyright-statement>
        <clause>
          <title>DOCUMENT PROT&#201;G&#201; PAR COPYRIGHT</title>
        <p id="boilerplate-year">&#169; ISO 2021</p>

      <p id="boilerplate-message">
    Droits de reproduction r&#233;serv&#233;s. Sauf indication contraire, aucune partie de cette publication ne
    peut &#234;tre reproduite ni utilis&#233;e sous quelque forme que ce soit et par aucun proc&#233;d&#233;, &#233;lectronique
    ou m&#233;canique, y compris la photocopie, l&#8217;affichage sur l&#8217;internet ou sur un Intranet, sans
    autorisation &#233;crite pr&#233;alable. Les demandes d&#8217;autorisation peuvent &#234;tre adress&#233;es &#224; l&#8217;ISO &#224;
    l&#8217;adresse ci-apr&#232;s ou au comit&#233; membre de l&#8217;ISO dans le pays du demandeur.
      </p>

      <p id="boilerplate-address" align="left">
        ISO copyright office<br/>
        Ch. de Blandonnet 8 &#8226; CP 401<br/>
        CH-1214 Vernier, Geneva, Switzerland<br/>
        Phone: +41 22 749 01 11<br/>
        Email: copyright@iso.org<br/>
        Website: www.iso.org
      </p>
        <p id="boilerplate-place">
        Publi&#233; en Suisse
      </p>
    </clause>
      </copyright-statement>


    </boilerplate>
          <sections>
            <terms id="H" obligation="normative" displayorder="1">
              <fmt-title>1&#xA0; Terms, Definitions, Symbols and Abbreviated Terms</fmt-title>
              <term id="J">
                <fmt-name>1.1</fmt-name>
                <fmt-preferred><p>Term2</p></fmt-preferred>
              </term>
            </terms>
          </sections>
    </metanorma>
    INPUT
  end

  after { FileUtils.rm_f ".asciidoc.log.txt" }

  it "registers against metanorma" do
    expect(processor).not_to be_nil
  end

  describe "#resolve_docx_template" do
    template_cases = [
      ["00", {}, :simple], ["10", {}, :simple], ["20", {}, :simple],
      ["30", {}, :simple], ["40", {}, :dis], ["50", {}, :dis],
      ["60.60", {}, :dis], ["90", {}, :dis], [nil, {}, :dis],
      ["20.20", {}, :simple], ["30.60", {}, :simple],
      ["\n  30 \n", {}, :simple], ["40", {}, :dis],
      ["90.93", {}, :dis],
      ["30", { isowordtemplate: "dis" }, :dis],
      ["20.20", { isowordtemplate: "dis" }, :dis],
      ["30.60", { isowordtemplate: "dis" }, :dis],
      ["\n  30 \n", { isowordtemplate: "dis" }, :dis],
      ["40", { isowordtemplate: "dis" }, :dis],
      ["60.60", { isowordtemplate: "simple" }, :simple],
      ["90.93", { isowordtemplate: "simple" }, :simple],
      ["40", { isowordtemplate: "simple" }, :simple],
      [nil, { isowordtemplate: "simple" }, :simple],
      [nil, { isowordtemplate: "dis" }, :dis]
    ]

    %i[string path].product([nil, "", "iso"]).each do |input_type, prefix|
      template_cases.each do |stage, options, template|
        context "with #{input_type} input, namespace prefix #{prefix.inspect}, stage #{stage || '(missing)'} and #{options}" do
          let(:xml) do
            namespace = "xmlns#{":#{prefix}" unless prefix.empty?}=\"http://riboseinc.com/isoxml\"" if prefix
            tag_prefix = prefix.to_s.empty? ? "" : "#{prefix}:"
            <<~XML
              <#{tag_prefix}metanorma #{namespace} flavor="iso">
                <#{tag_prefix}bibdata>
                  <#{tag_prefix}status>
                    #{"<#{tag_prefix}stage>#{stage}</#{tag_prefix}stage>" if stage}
                  </#{tag_prefix}status>
                </#{tag_prefix}bibdata>
              </#{tag_prefix}metanorma>
            XML
          end
          let(:xml_file) { Tempfile.new(["iso-stage", ".xml"]) }
          let(:template_input) { input_type == :path ? xml_file.path : xml }

          before do
            next unless input_type == :path

            xml_file.write(xml)
            xml_file.flush
          end

          after { xml_file.close! if input_type == :path }

          it "selects #{template}" do
            expect(processor.send(:resolve_docx_template, template_input, options))
              .to eq(template)
          end
        end
      end
    end
  end

  it "keeps processor methods within the length limit without exemptions" do
    output, status = Open3.capture2e("bundle", "exec", "rubocop",
                                     "--only", "Metrics/MethodLength", "--ignore-disable-comments",
                                     File.expand_path("../../lib/metanorma/iso/processor.rb", __dir__))
    expect(status.success?).to be(true), output
  end

  it "registers output formats against metanorma" do
    output = <<~OUTPUT
      [[:doc, "doc"], [:docx, "docx"], [:html, "html"], [:isosts, "iso.sts.xml"], [:pdf, "pdf"], [:presentation, "presentation.xml"], [:rxl, "rxl"], [:sts, "sts.xml"], [:sts_html, "sts.html"], [:xml, "xml"]]
    OUTPUT
    expect(processor.output_formats.sort.to_s).to be_xml_equivalent_to output.chop
  end

  it "registers version against metanorma" do
    expect(processor.version.to_s).to match(%r{^Metanorma::Iso })
  end

  describe "Word output routing" do
    let(:dir) { Dir.mktmpdir }
    let(:probe_input) do
      <<~XML
        <metanorma xmlns="http://riboseinc.com/isoxml" flavor="iso">
          <bibdata type="standard">
            <title language="en" format="text/plain" type="main">Probe</title>
            <docidentifier type="ISO">ISO 17664-1</docidentifier>
            <docnumber>17664</docnumber>
            <language>en</language>
            <script>Latn</script>
            <status><stage>20</stage></status>
            <copyright><from>2026</from>
              <owner><organization><name>ISO</name></organization></owner>
            </copyright>
          </bibdata>
          <sections>
            <clause id="c1" inline-header="false" obligation="normative">
              <title id="_">Scope</title>
              <p id="_">Test body.</p>
            </clause>
          </sections>
        </metanorma>
      XML
    end

    before { File.write(File.join(dir, "in.xml"), probe_input) }

    after { FileUtils.remove_entry(dir) }

    it "has no legacy isodoc Word (MHTML) converter" do
      expect([defined?(IsoDoc::Iso::WordConvert),
              defined?(IsoDoc::Iso::WordDISConvert)]).to all(be_nil)
    end

    context "with the adapter stubbed" do
      let(:adapter) { instance_double(IsoDoc::Iso::Docx::Adapter) }

      before do
        allow(IsoDoc::Iso::Docx::Adapter).to receive(:new).and_return(adapter)
        allow(adapter).to receive(:convert) { |_xml, path| File.binwrite(path, "PK") }
        processor.output(nil, File.join(dir, "in.xml"), File.join(dir, "out.doc"), :doc)
      end

      it "routes :doc through the uniword adapter" do
        expect(IsoDoc::Iso::Docx::Adapter).to have_received(:new).once
      end

      it "passes the requested .doc path to the adapter" do
        expect(adapter).to have_received(:convert)
          .with(anything, File.join(dir, "out.doc"))
      end

      it "writes only the requested .doc file" do
        expect(Dir.children(dir)).to contain_exactly("in.xml", "out.doc")
      end

      it "converts again for :docx even when the input and target are unchanged" do
        processor.output(nil, File.join(dir, "in.xml"), File.join(dir, "out.doc"), :docx)
        expect(adapter).to have_received(:convert).twice
      end

      it "converts again when the presentation XML changes" do
        File.utime(Time.now + 60, Time.now + 60, File.join(dir, "in.xml"))
        processor.output(nil, File.join(dir, "in.xml"), File.join(dir, "out.doc"), :doc)
        expect(adapter).to have_received(:convert).twice
      end
    end

    context "with :doc and :docx run concurrently" do
      let(:writes) { [] }

      before do
        adapter = instance_double(IsoDoc::Iso::Docx::Adapter)
        allow(IsoDoc::Iso::Docx::Adapter).to receive(:new).and_return(adapter)
        allow(adapter).to receive(:convert) do |_xml, path|
          writes << [path, described_class.word_output_lock(path).owned?]
          File.binwrite(path, "PK")
        end
        %w[doc docx].map do |f|
          Thread.new do
            described_class.new.output(nil, File.join(dir, "in.xml"),
                                       File.join(dir, "out.#{f}"), f.to_sym)
          end
        end.each(&:join)
      end

      it "holds the shared lock for each distinct output path" do
        expect(writes).to contain_exactly([File.join(dir, "out.doc"), true],
                                          [File.join(dir, "out.docx"), true])
      end
    end

    def expect_docx_package(path)
      Zip::File.open(path) do |zip|
        expect(zip.read("word/document.xml")).to include("Test body.")
        expect(zip.read("[Content_Types].xml")).to include("wordprocessingml.document.main+xml")
      end
    end

    it "keeps both Word packages when :doc and :docx are requested", :aggregate_failures do
      %i[doc docx].each do |format|
        processor.output(nil, File.join(dir, "in.xml"), File.join(dir, "out.#{format}"), format)
      end
      expect_docx_package(File.join(dir, "out.doc"))
      expect_docx_package(File.join(dir, "out.docx"))
    end

    %i[doc docx].each do |format|
      it "renders :#{format} from a presentation XML string without a source file" do
        target = File.join(dir, "out.#{format}")
        processor.output(probe_input, File.join(dir, "missing.presentation.xml"), target, format)
        expect_docx_package(target)
      end
    end

    it "preserves a non-XML source when the converter infers its output", :aggregate_failures do
      source = File.join(dir, "source.docx")
      File.binwrite(source, "Original document")
      IsoDoc::Iso::Docx::Converter.new({}).convert(source, probe_input)
      expect(File.binread(source)).to eq("Original document")
      expect_docx_package("#{source}.docx")
    end

    describe ":doc output" do
      let(:doc_out) { File.join(dir, "out.docx") }

      def convert_doc
        processor.output(nil, File.join(dir, "in.xml"), doc_out, :doc)
      end

      it "writes a DOCX package with a .docx name" do
        convert_doc
        content = File.binread(doc_out)
        expect(content).to start_with("PK"),
                           ":doc must produce a DOCX package, got: #{content.bytes[0, 16].inspect}"
      end

      it "does not print the EXPERIMENTAL marker for :doc" do
        expect { convert_doc }.not_to output(/EXPERIMENTAL/).to_stderr
      end
    end

    describe ":docx output" do
      let(:docx_out) { File.join(dir, "out.docx") }

      def convert_docx
        processor.output(nil, File.join(dir, "in.xml"), docx_out, :docx)
      end

      it "routes :docx through the uniword adapter as production output" do
        expect { convert_docx }.not_to output(/EXPERIMENTAL/).to_stderr
      end

      it "writes the uniword adapter's OPC package for :docx" do
        convert_docx
        content = File.binread(docx_out)
        failure = ":docx must produce an OPC package, got: #{content.bytes[0, 16].inspect}"
        expect(content).to start_with("PK"), failure
      end
    end
  end

  context "with a blank document" do
    let(:input) { "#{ASCIIDOC_BLANK_HDR}\n" }
    let(:output) do
      <<~OUTPUT
          #{BLANK_HDR_2}
          <sections/>
        </metanorma>
      OUTPUT
    end

    it "generates IsoDoc XML from a blank document" do
      expect(strip_guid(processor.input_to_isodoc(input, nil)))
        .to be_xml_equivalent_to strip_guid(output)
    end
  end

  context "with the native STS gate disabled" do
    before do
      Metanorma::Iso::Sts.enabled = false
      FileUtils.rm_f "test.xml"
      FileUtils.rm_f "test.sts.xml"
      FileUtils.rm_f "test.iso.sts.xml"
      File.write("test.xml", inputxml)
      processor.output(inputxml, "test.xml", "test.sts.xml", :sts)
      processor.output(inputxml, "test.xml", "test.iso.sts.xml", :isosts)
    end

    after { Metanorma::Iso::Sts.enabled = nil }

    it "generates STS from Metanorma XML via mnconvert (native gate off)", :aggregate_failures do
      expect(File.exist?("test.sts.xml")).to be true
      expect(File.exist?("test.iso.sts.xml")).to be true
    end
  end

  # Native document-model routing is the default; the transformer itself is
  # covered end-to-end in spec/sts. Here we assert the routing decision only.
  it "routes :isosts through the native driver by default (gate on)", :aggregate_failures do
    expect(Metanorma::Iso::Sts.enabled?).to be(true)
    expect(processor.document_transformers).to have_key(:isosts)
  end
end
