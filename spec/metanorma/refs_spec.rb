require "spec_helper"
require "relaton/iso"
require "relaton/iec"
require "relaton/ietf"
require "tmpdir"
require "webmock/rspec"

RSpec.describe Metanorma::Iso do
  let(:cache_dir) { Dir.mktmpdir("iso-refs-") }
  let(:local_cached_header) do
    LOCAL_CACHED_ISOBIB_BLANK_HDR.sub("spec/relatondb", cache_dir)
      .sub(":local-cache:", ":local-cache-only:")
  end

  let(:withdrawn_fixture) do
    File.expand_path(
      "../relatondb/cache/v2/docs/is/iso%2F31%2F8b026bccc81a78c0.xml", __dir__
    )
  end
  let(:withdrawn_input) do
    <<~INPUT
      #{local_cached_header}

      [bibliography]
      == Bibliography

      * [[[iso2,ISO 31-0]]]
    INPUT
  end
  let(:withdrawn_xml) do
    Nokogiri::XML(Asciidoctor.convert(withdrawn_input, *OPTIONS))
      .tap(&:remove_namespaces!)
  end

  after { FileUtils.remove_entry(cache_dir) }

  before(:each, :withdrawn_reference) { mock_withdrawn_references }

  it "renders withdrawn references offline with an existing source cache",
     :aggregate_failures, :withdrawn_reference do
    expect { withdrawn_xml }.not_to(change { File.binread(withdrawn_fixture) })
    expect(withdrawn_xml.at("//note[@type='Unpublished-Status']")&.text)
      .to include("Withdrawn")
    expect(File).to exist(File.join(cache_dir, "cache"))
  end

  it "suppresses status footnotes with biblio-status-notes false",
     :aggregate_failures do
    allow(Relaton::Db.configuration).to receive(:use_api).and_return(false)
    allow(Relaton::Iso::Bibliography).to receive(:get)
      .and_return(Relaton::Bib::Bibitem.from_xml(<<~XML))
        <bibitem id="_" anchor="x" type="standard">
          <fetched>2026-12-22</fetched>
          <title format="text/plain" language="en" script="Latn" type="title-main">Quantities and units — Part 0: General principles</title>
          <uri type="src">https://www.iso.org/standard/3621.html</uri>
          <docidentifier type="ISO" primary="true">ISO 31-0</docidentifier>
          <docnumber>31</docnumber>
          <contributor><role type="publisher"/><organization><name>International Organization for Standardization</name><abbreviation>ISO</abbreviation><uri>www.iso.org</uri></organization></contributor>
          <edition>3</edition>
          <language>en</language>
          <script>Latn</script>
          <status><stage>95</stage><substage>99</substage></status>
          <copyright><from>1992</from><owner><organization><name>ISO</name></organization></owner></copyright>
          <relation type="obsoletedBy"><bibitem><formattedref>ISO 80000-1:2009</formattedref><docidentifier type="ISO" primary="true">ISO 80000-1:2009</docidentifier><date type="published"><on>2009-11-17</on></date></bibitem></relation>
          <place><city>Geneva</city></place>
        </bibitem>
      XML
    body = <<~INPUT
      <<iso2,clause=1>>

      [bibliography]
      == Bibliography

      * [[[iso2,ISO 31-0]]]
    INPUT
    default_xml = Asciidoctor.convert(local_cached_header + body, *OPTIONS)
    expect(default_xml).to include("Unpublished-Status")
    expect(default_xml).to include("Withdrawn.")
    suppressed = local_cached_header.sub(
      /^(:local-cache-only:[^\n]*)\n/, "\\1\n:biblio-status-notes: false\n"
    )
    xml = Asciidoctor.convert(suppressed + body, *OPTIONS)
    expect(xml).not_to include("Unpublished-Status")
    expect(xml).not_to include("Withdrawn.")
    expect(xml).not_to include("<fn")
  end

  it "processes draft ISO reference" do
    mock_fdis_iso
    mock_fdis_iec
    input = <<~INPUT
      #{ISOBIB_BLANK_HDR}
      == Clause
      <<iso123>>
      <<iso123>>
      A.footnote:[a footnote]
      <<fdis>>
      <<fdis>>

      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:--]]] footnote:[The standard is in press] _Standard_
      * [[[fdis,ISO/FDIS 17664-1:2020]]] Title
      * [[[fdis2,IEC PWI 100-44 ED1]]] Title
    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR_2}
          <sections>
             <clause id="_" inline-header="false" obligation="normative">
                <title id="_">Clause</title>
                <p id="_">
                   <eref type="inline" bibitemid="iso123" citeas="ISO 123:--"/>
                   <fn id="_" reference="1">
                      <p id="_">The standard is in press</p>
                   </fn>
                   <eref type="inline" bibitemid="iso123" citeas="ISO 123:--"/>
                   A.
                   <fn id="_" reference="2">
                      <p id="_">a footnote</p>
                   </fn>
                   <eref type="inline" bibitemid="fdis" citeas="ISO 17664-1:—"/>
                   <fn id="_" reference="3">
                      <p id="_">Under preparation. Stage at the time of publication: ISO/FDIS 17664-1:#{Date.today.year}.</p>
                   </fn>
                   <eref type="inline" bibitemid="fdis" citeas="ISO 17664-1:—"/>
                </p>
             </clause>
          </sections>
          <bibliography>
             <references id="_" normative="true" obligation="informative">
                <title id="_">Normative references</title>
                <p id="_">The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document. For dated references, only the edition cited applies. For undated references, the latest edition of the referenced document (including any amendments) applies.</p>
                <bibitem anchor="iso123" id="_" type="standard">
                   <title format="text/plain">Standard</title>
                   <docidentifier type="ISO">ISO 123:—</docidentifier>
                   <docnumber>123</docnumber>
                   <date type="published">
                      <on>–</on>
                   </date>
                   <contributor>
                      <role type="publisher"/>
                      <organization>
                         <name>International Organization for Standardization</name>
                         <abbreviation>ISO</abbreviation>
                      </organization>
                   </contributor>
                   <note format="text/plain" type="Unpublished-Status">The standard is in press</note>
                   <language>en</language>
                   <script>Latn</script>
                </bibitem>
                <bibitem id="_" type="standard" anchor="fdis">
                   <fetched/>
                   <title type="title-intro" format="text/plain" language="fr" script="Latn">Traitement de produits de soins de santé</title>
                   <title type="title-main" format="text/plain" language="fr" script="Latn">Informations relatives au traitement des dispositifs médicaux à fournir par le fabricant du dispositif</title>
                   <title type="title-part" format="text/plain" language="fr" script="Latn">Partie 1: Titre manque</title>
                   <title type="main" format="text/plain" language="fr" script="Latn">Traitement de produits de soins de santé — Informations relatives au traitement des dispositifs médicaux à fournir par le fabricant du dispositif — Partie 1: Titre manque</title>
                   <uri type="src">https://www.iso.org/standard/81720.html</uri>
                   <uri type="rss">https://www.iso.org/contents/data/standard/08/17/81720.detail.rss</uri>
                   <docidentifier type="ISO">ISO 17664-1:—</docidentifier>
                   <docidentifier type="URN">urn:iso:std:iso-fdis:17664:-1:ed-1:fr</docidentifier>
                   <docnumber>17664</docnumber>
                   <contributor>
                      <role type="publisher"/>
                      <organization>
                         <name>International Organization for Standardization</name>
                         <abbreviation>ISO</abbreviation>
                         <uri>www.iso.org</uri>
                      </organization>
                   </contributor>
                   <edition>1</edition>
                   <note type="Unpublished-Status">
                      <p id="_">Under preparation. Stage at the time of publication: ISO/FDIS 17664-1:#{Date.today.year}.</p>
                   </note>
                   <language>en</language>
                   <language>fr</language>
                   <script>Latn</script>
                   <status>
                      <stage>50</stage>
                      <substage>00</substage>
                   </status>
                   <copyright>
                      <from>unknown</from>
                      <owner>
                         <organization>
                            <name>ISO/FDIS</name>
                         </organization>
                      </owner>
                   </copyright>
                   <place><city>Geneva</city></place>
                </bibitem>
                <bibitem id="_" type="standard" anchor="fdis2">
                   <fetched/>
                   <title type="title-intro" format="text/plain" language="fr" script="Latn">Traitement de produits de soins de santé</title>
                   <title type="title-main" format="text/plain" language="fr" script="Latn">Informations relatives au traitement des dispositifs médicaux à fournir par le fabricant du dispositif</title>
                   <title type="title-part" format="text/plain" language="fr" script="Latn">Partie 1: Titre manque</title>
                   <title type="main" format="text/plain" language="fr" script="Latn">Traitement de produits de soins de santé — Informations relatives au traitement des dispositifs médicaux à fournir par le fabricant du dispositif — Partie 1: Titre manque</title>
                   <uri type="src">https://www.iso.org/standard/81720.html</uri>
                   <uri type="rss">https://www.iso.org/contents/data/standard/08/17/81720.detail.rss</uri>
                   <docidentifier type="IEC">IEC 100-44:— ED1</docidentifier>
                   <docidentifier type="URN">urn:iso:std:iso-fdis:17664:-1:ed-1:fr</docidentifier>
                   <docnumber>17664</docnumber>
                   <contributor>
                      <role type="publisher"/>
                      <organization>
                         <name>International Electrotechnical Commission</name>
                         <abbreviation>IEC</abbreviation>
                         <uri>www.iso.org</uri>
                      </organization>
                   </contributor>
                   <edition>1</edition>
                   <note type="Unpublished-Status">
                      <p id="_">Under preparation. Stage at the time of publication: IEC PWI 100-44:#{Date.today.year} ED1.</p>
                   </note>
                   <language>en</language>
                   <language>fr</language>
                   <script>Latn</script>
                   <status>
                      <stage>50</stage>
                      <substage>00</substage>
                   </status>
                   <copyright>
                      <from>unknown</from>
                      <owner>
                         <organization>
                            <name>ISO/FDIS</name>
                         </organization>
                      </owner>
                   </copyright>
                   <place><city>Geneva</city></place>
                </bibitem>
             </references>
          </bibliography>
       </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "keeps the DAM stage in draft supplement references" do
    allow(Relaton::Iso::Bibliography).to receive(:get).and_return(
      Relaton::Bib::Bibitem.from_xml(<<~"BIBITEM")
        <bibitem id="_" type="standard">
          <fetched>#{Date.today}</fetched>
          <title format="text/plain" language="en" script="Latn">Document management</title>
          <docidentifier type="ISO" primary="true">ISO 32000-2:2020/DAM 1</docidentifier>
          <docnumber>32000</docnumber>
          <date type="published"><on>2020</on></date>
          <contributor>
            <role type="publisher"/>
            <organization>
              <name>International Organization for Standardization</name>
              <abbreviation>ISO</abbreviation>
            </organization>
          </contributor>
          <status><stage>40</stage></status>
          <language>en</language>
          <script>Latn</script>
        </bibitem>
      BIBITEM
    )
    input = <<~INPUT
      #{ISOBIB_BLANK_HDR}
      == Clause
      <<dam1>>

      [bibliography]
      == Normative References

      * [[[dam1,ISO 32000-2:2020/DAM 1]]] Document management
    INPUT
    xml = strip_guid(Asciidoctor.convert(input, *OPTIONS))
    expect(xml).to include("citeas=\"ISO\u00a032000-2:2020/DAM\u00a01:\u2014\"")
    expect(xml).not_to match(%r{/[  ]1:})
    expect(xml).to include(
      "Stage at the time of publication: " \
      "ISO 32000-2:2020/DAM 1:#{Date.today.year}.",
    )
  end

  it "processes all-parts ISO reference" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}

      == Clause

      <<iso123>>

      [bibliography]
      == Normative References

      * [[[iso123,ISO 123:1066 (all parts)]]] _Standard_
    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR_2}
        <sections>
          <clause id="_" inline-header="false" obligation="normative">
            <title id="_">Clause</title>
            <p id="_">
              <eref bibitemid="iso123" citeas="ISO&#xa0;123:1066" type="inline"/>
            </p>
          </clause>
        </sections>
        <bibliography>
          <references id="_" normative="true" obligation="informative">
            <title id="_">Normative references</title>
            <p id="_">The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document. For dated references, only the edition cited applies. For undated references, the latest edition of the referenced document (including any amendments) applies.</p>
            <bibitem id="_" anchor="iso123" type="standard">
              <title format="text/plain">Standard</title>
              <docidentifier>ISO 123:1066 (all parts)</docidentifier>
              <docnumber>123</docnumber>
              <date type="published">
                <on>1066</on>
              </date>
              <contributor>
                <role type="publisher"/>
                <organization>
                  <name>International Organization for Standardization</name>
                  <abbreviation>ISO</abbreviation>
                </organization>
              </contributor>
              <language>en</language>
              <script>Latn</script>
              <extent type="part">
                <referenceFrom>all</referenceFrom>
              </extent>
            </bibitem>
          </references>
        </bibliography>
      </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "processes non-ISO reference in Normative References" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [bibliography]
      == Normative References

      * [[[iso123,XYZ 123:1066 (all parts)]]] _Standard_
    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR_2}
        <sections>

        </sections>
        <bibliography>
          <references id="_" normative="true" obligation="informative">
            <title id="_">Normative references</title>
            <p id="_">The following documents are referred to in the text in such a way that some or all of their content constitutes requirements of this document. For dated references, only the edition cited applies. For undated references, the latest edition of the referenced document (including any amendments) applies.</p>
            <bibitem id="_" anchor="iso123">
              <formattedref format="application/x-isodoc+xml">
                <em>Standard</em>
              </formattedref>
              <docidentifier>XYZ 123:1066 (all parts)</docidentifier>
              <docnumber>123:1066 (all parts)</docnumber>
              <language>en</language>
              <script>Latn</script>
            </bibitem>
          </references>
        </bibliography>
      </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "processes non-ISO reference in Bibliography" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [bibliography]
      == Bibliography

      * [[[iso123,1]]] _Standard_
    INPUT
    output = <<~OUTPUT
      #{BLANK_HDR_2}
        <sections>

        </sections>
        <bibliography>
          <references id="_" normative="false" obligation="informative">
            <title id="_">Bibliography</title>
            <bibitem id="_" anchor="iso123">
              <formattedref format="application/x-isodoc+xml">
                <em>Standard</em>
              </formattedref>
              <docidentifier type="metanorma">[1]</docidentifier>
              <language>en</language>
              <script>Latn</script>
            </bibitem>
          </references>
        </bibliography>
      </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  it "sort ISO references in Bibliography" do
    input = <<~INPUT
      #{ASCIIDOC_BLANK_HDR}
      [bibliography]
      == Bibliography

      * [[[iso1,ISO 8000-110]]]
      * [[[iso2,ISO 8000-61]]]
      * [[[iso3,ISO 8000-8]]]
      * [[[iso4,ISO 9]]]
      * [[[iso5,ISO/IEEE 32675]]]
      * [[[iso6,ISO/IEC 646]]]
    INPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    expect(xml.xpath("//xmlns:bibliography//xmlns:docidentifier").map(&:text))
      .to be_xml_equivalent_to ["ISO 9", "ISO 8000-8", "ISO 8000-61",
                            "ISO 8000-110", "ISO/IEC 646", "ISO/IEEE 32675"]
  end

  # metanorma/metanorma-oiml#12: the publisher sort order is configurable via
  # :sort-biblio-<abbrev>: <rank>: <name> document attributes (set directly or
  # injected by a metanorma-taste config). The default ISO-before-IEC ordering
  # flips when IEC is ranked ahead of ISO.
  it "overrides the publisher sort order via :sort-biblio- attributes" do
    hdr = ASCIIDOC_BLANK_HDR.sub(
      ":no-isobib:\n",
      ":no-isobib:\n" \
      ":sort-biblio-IEC: 1: International Electrotechnical Commission\n" \
      ":sort-biblio-ISO: 2: International Organization for Standardization\n",
    )
    input = <<~INPUT
      #{hdr}
      [bibliography]
      == Bibliography

      * [[[iso1,ISO 9]]]
      * [[[iec1,IEC 60050]]]
    INPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    expect(xml.xpath("//xmlns:bibliography//xmlns:docidentifier").map(&:text))
      .to be_xml_equivalent_to ["IEC 60050", "ISO 9"]
  end

  it "renders withdrawn and cancelled ISO references" do
    mock_withdrawn_references
    input = <<~INPUT
      #{local_cached_header}

      <<iso1,clause=1>>
      <<iso2,clause=1>>

      [bibliography]
      == Bibliography

      * [[[iso1,ISO 683-3:2019]]]
      * [[[iso2,ISO 31-0]]]
    INPUT
    output = <<~OUTPUT
       #{BLANK_HDR_2}
        <preface>
           <foreword id="_" obligation="informative">
             <title id="_">Foreword</title>
             <p id="_">
               <eref type="inline" bibitemid="iso1" citeas="ISO 683-3:2019">
                 <localityStack>
                   <locality type="clause">
                     <referenceFrom>1</referenceFrom>
                   </locality>
                 </localityStack>
               </eref>
               <fn id="_" reference="1">
                 <p id="_">Withdrawn.</p>
               </fn>
               <eref type="inline" bibitemid="iso2" citeas="ISO 31-0">
                 <localityStack>
                   <locality type="clause">
                     <referenceFrom>1</referenceFrom>
                   </locality>
                 </localityStack>
               </eref>
               <fn id="_" reference="1">
                 <p id="_">Withdrawn.</p>
               </fn>
             </p>
           </foreword>
         </preface>
       <sections/>
         <bibliography>
            <references id="_" normative="false" obligation="informative">
               <title id="_">Bibliography</title>
             <bibitem id="_" type="standard" anchor="iso2">
               <fetched/>
               <title language="en" script="Latn" type="title-main">Quantities and units</title>
               <title language="en" script="Latn" type="title-part">Part 0: General principles</title>
               <title language="en" script="Latn" type="main">Quantities and units — Part 0: General principles</title>
               <title language="fr" script="Latn" type="title-main">Grandeurs et unités</title>
               <title language="fr" script="Latn" type="title-part">Partie 0: Principes généraux</title>
               <title language="fr" script="Latn" type="main">Grandeurs et unités — Partie 0: Principes généraux</title>
               <uri type="src">https://www.iso.org/standard/3621.html</uri>
               <uri type="obp">https://www.iso.org/obp/ui/en/#!iso:std:3621:en</uri>
               <uri type="rss">https://www.iso.org/contents/data/standard/00/36/3621.detail.rss</uri>
               <docidentifier type="ISO" primary="true">ISO 31-0</docidentifier>
               <docidentifier type="iso-reference">ISO 31-0(E)</docidentifier>
               <docidentifier type="URN">urn:iso:std:iso:31:-0:stage-95.99</docidentifier>
               <docnumber>31</docnumber>
               <contributor>
                 <role type="publisher"/>
                 <organization>
                   <name>International Organization for Standardization</name>
                   <abbreviation>ISO</abbreviation>
                   <uri>www.iso.org</uri>
                 </organization>
               </contributor>
               <contributor>
                 <role type="author">
                   <description>committee</description>
                 </role>
                 <organization>
                   <name>International Organization for Standardization</name>
                   <subdivision type="technical-committee" subtype="TC">
                     <name>Quantities and units</name>
                     <identifier>ISO/TC 12</identifier>
                   </subdivision>
                   <abbreviation>ISO</abbreviation>
                 </organization>
               </contributor>
               <edition>3</edition>
               <note type="Unpublished-Status">
                 <p id="_">Withdrawn.</p>
               </note>
               <language>en</language>
               <language>fr</language>
               <script>Latn</script>
               <status>
                 <stage>95</stage>
                 <substage>99</substage>
               </status>
               <copyright>
                 <from>1992</from>
                 <owner>
                   <organization>
                     <name>ISO</name>
                   </organization>
                 </owner>
               </copyright>
               <relation type="obsoletes">
                 <bibitem>
                   <formattedref>ISO 31-0:1981</formattedref>
                   <docidentifier type="ISO" primary="true">ISO 31-0:1981</docidentifier>
                   <date type="published">
                     <on>1981-07-01</on>
                   </date>
                 </bibitem>
               </relation>
               <relation type="obsoletedBy">
                 <bibitem>
                   <formattedref>ISO 80000-1:2009</formattedref>
                   <docidentifier type="ISO" primary="true">ISO 80000-1:2009</docidentifier>
                   <date type="published">
                     <on>2009-11-17</on>
                   </date>
                 </bibitem>
               </relation>
               <relation type="updatedBy">
                 <bibitem>
                   <formattedref>ISO 31-0:1992/Amd 1:1998</formattedref>
                   <docidentifier type="ISO" primary="true">ISO 31-0:1992/Amd 1:1998</docidentifier>
                   <date type="published">
                     <on>1998-12-20</on>
                   </date>
                 </bibitem>
               </relation>
               <relation type="updatedBy">
                 <bibitem>
                   <formattedref>ISO 31-0:1992/Amd 2:2005</formattedref>
                   <docidentifier type="ISO" primary="true">ISO 31-0:1992/Amd 2:2005</docidentifier>
                   <date type="published">
                     <on>2005-10-05</on>
                   </date>
                 </bibitem>
               </relation>
               <relation type="instanceOf">
                 <bibitem type="standard">
                   <title language="en" script="Latn" type="title-main">Quantities and units</title>
                   <title language="en" script="Latn" type="title-part">Part 0: General principles</title>
                   <title language="en" script="Latn" type="main">Quantities and units — Part 0: General principles</title>
                   <title language="fr" script="Latn" type="title-main">Grandeurs et unités</title>
                   <title language="fr" script="Latn" type="title-part">Partie 0: Principes généraux</title>
                   <title language="fr" script="Latn" type="main">Grandeurs et unités — Partie 0: Principes généraux</title>
                   <uri type="src">https://www.iso.org/standard/3621.html</uri>
                   <uri type="obp">https://www.iso.org/obp/ui/en/#!iso:std:3621:en</uri>
                   <uri type="rss">https://www.iso.org/contents/data/standard/00/36/3621.detail.rss</uri>
                   <docidentifier type="ISO" primary="true">ISO 31-0:1992</docidentifier>
                   <docidentifier type="iso-undated">ISO 31-0</docidentifier>
                   <docidentifier type="iso-reference">ISO 31-0:1992(E)</docidentifier>
                   <docidentifier type="URN">urn:iso:std:iso:31:-0:stage-95.99</docidentifier>
                   <docnumber>31</docnumber>
                   <date type="published">
                     <on>1992-07-23</on>
                   </date>
                   <contributor>
                     <role type="publisher"/>
                     <organization>
                       <name>International Organization for Standardization</name>
                       <abbreviation>ISO</abbreviation>
                       <uri>www.iso.org</uri>
                     </organization>
                   </contributor>
                   <contributor>
                     <role type="author">
                       <description>committee</description>
                     </role>
                     <organization>
                       <name>International Organization for Standardization</name>
                       <subdivision type="technical-committee" subtype="TC">
                         <name>Quantities and units</name>
                         <identifier>ISO/TC 12</identifier>
                       </subdivision>
                       <abbreviation>ISO</abbreviation>
                     </organization>
                   </contributor>
                   <edition>3</edition>
                   <note type="Unpublished-Status">
                     <p id="_">Withdrawn.</p>
                   </note>
                   <language>en</language>
                   <language>fr</language>
                   <script>Latn</script>
                   <abstract language="en" script="Latn">Gives general information about principles concerning physical quantities, equations, quantity and unit symbols, and coherent unit systems, especially the International System of Units, SI, including recommendations for printing symbols and numbers. Annex A includes a guide to terms used in names for physical quantities, Annex B a guide to the rounding of numbers, Annex C international organizations in the field of quantities and units.</abstract>
                   <status>
                     <stage>95</stage>
                     <substage>99</substage>
                   </status>
                   <copyright>
                     <from>1992</from>
                     <owner>
                       <organization>
                         <name>ISO</name>
                       </organization>
                     </owner>
                   </copyright>
                   <relation type="obsoletes">
                     <bibitem>
                       <formattedref>ISO 31-0:1981</formattedref>
                       <docidentifier type="ISO" primary="true">ISO 31-0:1981</docidentifier>
                       <date type="published">
                         <on>1981-07-01</on>
                       </date>
                     </bibitem>
                   </relation>
                   <relation type="obsoletedBy">
                     <bibitem>
                       <formattedref>ISO 80000-1:2009</formattedref>
                       <docidentifier type="ISO" primary="true">ISO 80000-1:2009</docidentifier>
                       <date type="published">
                         <on>2009-11-17</on>
                       </date>
                     </bibitem>
                   </relation>
                   <relation type="updatedBy">
                     <bibitem>
                       <formattedref>ISO 31-0:1992/Amd 1:1998</formattedref>
                       <docidentifier type="ISO" primary="true">ISO 31-0:1992/Amd 1:1998</docidentifier>
                       <date type="published">
                         <on>1998-12-20</on>
                       </date>
                     </bibitem>
                   </relation>
                   <relation type="updatedBy">
                     <bibitem>
                       <formattedref>ISO 31-0:1992/Amd 2:2005</formattedref>
                       <docidentifier type="ISO" primary="true">ISO 31-0:1992/Amd 2:2005</docidentifier>
                       <date type="published">
                         <on>2005-10-05</on>
                       </date>
                     </bibitem>
                   </relation>
                   <place>
                     <city>Geneva</city>
                   </place>
                 </bibitem>
               </relation>
               <place>
                 <city>Geneva</city>
               </place>
             </bibitem>
             <bibitem id="_" type="standard" anchor="iso1">
               <fetched/>
               <title language="en" script="Latn" type="title-main">Heat-treatable steels, alloy steels and free-cutting steels</title>
               <title language="en" script="Latn" type="title-part">Part 3: Case-hardening steels</title>
               <title language="en" script="Latn" type="main">Heat-treatable steels, alloy steels and free-cutting steels — Part 3: Case-hardening steels</title>
               <title language="fr" script="Latn" type="title-main">Aciers pour traitement thermique, aciers alliés et aciers pour décolletage</title>
               <title language="fr" script="Latn" type="title-part">Partie 3: Aciers pour cémentation</title>
               <title language="fr" script="Latn" type="main">Aciers pour traitement thermique, aciers alliés et aciers pour décolletage — Partie 3: Aciers pour cémentation</title>
               <uri type="src">https://www.iso.org/standard/76389.html</uri>
               <uri type="obp">https://www.iso.org/obp/ui/en/#!iso:std:76389:en</uri>
               <uri type="rss">https://www.iso.org/contents/data/standard/07/63/76389.detail.rss</uri>
               <docidentifier type="ISO" primary="true">ISO 683-3:2019</docidentifier>
               <docidentifier type="iso-undated">ISO 683-3</docidentifier>
               <docidentifier type="iso-reference">ISO 683-3:2019(E)</docidentifier>
               <docidentifier type="URN">urn:iso:std:iso:683:-3:stage-95.99</docidentifier>
               <docnumber>683</docnumber>
               <date type="published">
                 <on>2019-01-15</on>
               </date>
               <contributor>
                 <role type="publisher"/>
                 <organization>
                   <name>International Organization for Standardization</name>
                   <abbreviation>ISO</abbreviation>
                   <uri>www.iso.org</uri>
                 </organization>
               </contributor>
               <contributor>
                 <role type="author">
                   <description>committee</description>
                 </role>
                 <organization>
                   <name>International Organization for Standardization</name>
                   <subdivision type="technical-committee" subtype="TC">
                     <name>Heat treatable and alloy steels</name>
                     <identifier>ISO/TC 17/SC 4</identifier>
                   </subdivision>
                   <abbreviation>ISO</abbreviation>
                 </organization>
               </contributor>
               <edition>3</edition>
               <note type="Unpublished-Status">
                 <p id="_">Withdrawn.</p>
               </note>
               <language>en</language>
               <language>fr</language>
               <script>Latn</script>
               <abstract language="en" script="Latn">This document specifies the technical delivery requirements for — semi-finished products, hot formed, e.g. blooms, billets, slabs (see NOTE 1), — bars (see NOTE 1), — wire rod, — finished flat products, and — hammer or drop forgings (see NOTE 1) manufactured from the case-hardening non-alloy or alloy steels listed in Table 3 and supplied in one of the heat-treatment conditions given for the different types of products in Table 1 and in one of the surface conditions given in Table 2. The steels are, in general, intended for the manufacture of case-hardened machine parts. NOTE 1 Hammer-forged semi-finished products (blooms, billets, slabs, etc.), seamless rolled rings and hammer-forged bars are covered under semi-finished products or bars and not under the term “hammer and drop forgings”. NOTE 2 For International Standards relating to steels complying with the requirements for the chemical composition in Table 3, however, supplied in other product forms or treatment conditions than given above or intended for special applications, and for other related International Standards, see the Bibliography. In special cases, variations in these technical delivery requirements or additions to them can form the subject of an agreement at the time of enquiry and order (see 5.2 and Annex A). In addition to this document, the general technical delivery requirements of ISO 404 are applicable.</abstract>
               <status>
                 <stage>95</stage>
                 <substage>99</substage>
               </status>
               <copyright>
                 <from>2019</from>
                 <owner>
                   <organization>
                     <name>ISO</name>
                   </organization>
                 </owner>
               </copyright>
               <relation type="obsoletes">
                 <bibitem>
                   <formattedref>ISO 683-3:2016</formattedref>
                   <docidentifier type="ISO" primary="true">ISO 683-3:2016</docidentifier>
                   <date type="published">
                     <on>2016-07-04</on>
                   </date>
                 </bibitem>
               </relation>
               <relation type="obsoletedBy">
                 <bibitem>
                   <formattedref>ISO 683-3:2022</formattedref>
                   <docidentifier type="ISO" primary="true">ISO 683-3:2022</docidentifier>
                   <date type="published">
                     <on>2022-01-21</on>
                   </date>
                 </bibitem>
               </relation>
               <place>
                 <city>Geneva</city>
               </place>
             </bibitem>
           </references>
         </bibliography>
       </metanorma>
    OUTPUT
    expect(strip_guid(Asciidoctor.convert(input, *OPTIONS)))
      .to be_xml_equivalent_to output
  end

  # metanorma/metanorma-standoc#941: ISO 31-0 was withdrawn on 2009-11-17
  # (obsoletedBy ISO 80000-1:2009). A document published in 2005 must not show
  # it as withdrawn; a document published in 2015 must.
  it "suppresses a withdrawn-reference note when the withdrawal postdates publication" do
    mock_withdrawn_references
    input = <<~INPUT
      #{local_cached_header.sub(':nodoc:', ":nodoc:\n:copyright-year: 2005")}

      [bibliography]
      == Bibliography

      * [[[iso2,ISO 31-0]]]
    INPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml.remove_namespaces!
    note = xml.at("//bibitem[@anchor='iso2']/note[@type='Unpublished-Status']")
    expect(note).to be_nil
  end

  it "keeps a withdrawn-reference note when the withdrawal predates publication" do
    mock_withdrawn_references
    input = <<~INPUT
      #{local_cached_header.sub(':nodoc:', ":nodoc:\n:copyright-year: 2015")}

      [bibliography]
      == Bibliography

      * [[[iso2,ISO 31-0]]]
    INPUT
    xml = Nokogiri::XML(Asciidoctor.convert(input, *OPTIONS))
    xml.remove_namespaces!
    note = xml.at("//bibitem[@anchor='iso2']/note[@type='Unpublished-Status']")
    expect(note&.text).to include("Withdrawn")
  end

  private

  def mock_withdrawn_references
    stub_request(:any, /.*/).to_raise("Unexpected HTTP request")
    fixtures = File.expand_path("../relatondb/cache/v2/docs/is", __dir__)
    allow(Relaton::Iso::Bibliography).to receive(:get) do |id, _year, _opts|
      filename = case id.to_s
                 when /\AISO 31-0/ then "iso%2F31%2F8b026bccc81a78c0.xml"
                 when /\AISO 683-3/ then "iso%2F683%2F17fa7275475e8674.xml"
                 else raise "Unexpected reference: #{id}"
                 end
      Relaton::Bib::Bibitem.from_xml(File.read(File.join(fixtures, filename)))
    end
  end

  # relaton#205: the flavor's `get` receives the parsed pubid object when
  # the reference parses as one, else the raw String. Match on the rendered
  # reference so the stub binds on either relaton generation.
  def relaton_ref(code)
    satisfy("a reference rendering as #{code.inspect}") { |ref| ref.to_s == code }
  end

  def mock_fdis_iso
    expect(Relaton::Iso::Bibliography).to receive(:get)
      .with(relaton_ref("ISO/FDIS 17664-1"), "2020", anything) do
      Relaton::Bib::Bibitem.from_xml(<<~"OUTPUT")
        <bibitem id="_" anchor="x" type="standard">
          <fetched>#{Date.today}</fetched>
          <title format="text/plain" language="fr" script="Latn" type="title-intro">Traitement de produits de soins de santé</title>
          <title format="text/plain" language="fr" script="Latn" type="title-main">Informations relatives au traitement des dispositifs médicaux à fournir par le fabricant du dispositif</title>
          <title format="text/plain" language="fr" script="Latn" type="title-part">Partie 1: Titre manque</title>
          <title format="text/plain" language="fr" script="Latn" type="main">Traitement de produits de soins de santé — Informations relatives au traitement des dispositifs médicaux à fournir par le fabricant du dispositif — Partie 1: Titre manque</title>
          <uri type="src">https://www.iso.org/standard/81720.html</uri>
          <uri type="rss">https://www.iso.org/contents/data/standard/08/17/81720.detail.rss</uri>
          <docidentifier type="ISO">ISO/FDIS 17664-1:2020</docidentifier>
          <docidentifier type="URN">urn:iso:std:iso-fdis:17664:-1:ed-1:fr</docidentifier>
          <docnumber>17664</docnumber>
          <contributor>
            <role type="publisher"/>
            <organization>
              <name>International Organization for Standardization</name>
              <abbreviation>ISO</abbreviation>
              <uri>www.iso.org</uri>
            </organization>
          </contributor>
          <edition>1</edition>
          <language>en</language>
          <language>fr</language>
          <script>Latn</script>
          <status>
            <stage>50</stage>
            <substage>00</substage>
          </status>
          <copyright>
            <from>unknown</from>
            <owner>
              <organization>
                <name>ISO/FDIS</name>
              </organization>
            </owner>
          </copyright>
          <place><city>Geneva</city></place>
        </bibitem>
      OUTPUT
    end

    def mock_fdis_iec
      expect(Relaton::Iec::Bibliography).to receive(:get)
        .with(relaton_ref("IEC PWI 100-44 ED1"), nil, anything) do
        Relaton::Bib::Bibitem.from_xml(<<~"OUTPUT")
          <bibitem id="_" anchor="x" type="standard">
            <fetched>#{Date.today}</fetched>
            <title format="text/plain" language="fr" script="Latn" type="title-intro">Traitement de produits de soins de santé</title>
            <title format="text/plain" language="fr" script="Latn" type="title-main">Informations relatives au traitement des dispositifs médicaux à fournir par le fabricant du dispositif</title>
            <title format="text/plain" language="fr" script="Latn" type="title-part">Partie 1: Titre manque</title>
            <title format="text/plain" language="fr" script="Latn" type="main">Traitement de produits de soins de santé — Informations relatives au traitement des dispositifs médicaux à fournir par le fabricant du dispositif — Partie 1: Titre manque</title>
            <uri type="src">https://www.iso.org/standard/81720.html</uri>
            <uri type="rss">https://www.iso.org/contents/data/standard/08/17/81720.detail.rss</uri>
            <docidentifier type="IEC">IEC PWI 100-44 ED1</docidentifier>
            <docidentifier type="URN">urn:iso:std:iso-fdis:17664:-1:ed-1:fr</docidentifier>
            <docnumber>17664</docnumber>
            <contributor>
              <role type="publisher"/>
              <organization>
                <name>International Electrotechnical Commission</name>
                <abbreviation>IEC</abbreviation>
                <uri>www.iso.org</uri>
              </organization>
            </contributor>
            <edition>1</edition>
            <language>en</language>
            <language>fr</language>
            <script>Latn</script>
            <status>
              <stage>50</stage>
              <substage>00</substage>
            </status>
            <copyright>
              <from>unknown</from>
              <owner>
                <organization>
                  <name>ISO/FDIS</name>
                </organization>
              </owner>
            </copyright>
                        <place>
               <city>Geneva</city>
            </place>
          </bibitem>
        OUTPUT
      end
    end
  end
end
