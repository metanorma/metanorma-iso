require "spec_helper"

RSpec.describe Metanorma::Requirements::Iso::Modspec do
  it "processes permissions" do
    input = <<~INPUT
              <ogc-standard xmlns="https://standards.opengeospatial.org/document">
          <preface><foreword id="A"><title>Preface</title>
          <permission model="ogc" id="A1">
          <title>First</title>
        <identifier>/ogc/recommendation/wfs/2</identifier>
        <inherit>/ss/584/2015/level/1</inherit>
        <inherit><eref type="inline" bibitemid="rfc2616" citeas="RFC 2616">RFC 2616 (HTTP/1.1)</eref></inherit>
        <subject>user</subject>
        <classification> <tag>control-class</tag> <value>Technical</value> </classification><classification> <tag>priority</tag> <value>P0</value> </classification><classification> <tag>family</tag> <value>System and Communications Protection</value> </classification><classification> <tag>family</tag> <value>System and Communications Protocols</value> </classification>
        <description>
          <p id="_">I recommend <em>this</em>.</p>
        </description>
        <specification exclude="true" type="tabular">
          <p id="_">This is the object of the recommendation:</p>
          <table id="A1">
            <tbody>
              <tr>
                <td style="text-align: left;">Object</td>
                <td style="text-align: left;">Value</td>
                <td style="text-align: left;">Accomplished</td>
              </tr>
            </tbody>
          </table>
        </specification>
        <description>
        <dl>
        <dt>A</dt><dd>B</dd>
        <dt>C</dt><dd>D</dd>
        </dl>
        </description>
        <measurement-target exclude="false">
          <p id="_">The measurement target shall be measured as:</p>
          <formula id="B">
            <stem type="AsciiMath">r/1 = 0</stem>
          </formula>
        </measurement-target>
        <verification exclude="false">
          <p id="_">The following code will be run for verification:</p>
          <sourcecode id="_">CoreRoot(success): HttpResponse
            if (success)
            recommendation(label: success-response)
            end
          </sourcecode>
        </verification>
        <import exclude="true">
          <sourcecode id="_">success-response()</sourcecode>
        </import>
        <component class="test-purpose"><p>TEST PURPOSE</p></component>
        <component class="test-method"><p>TEST METHOD</p></component>
        <component class="conditions"><p>CONDITIONS</p></component>
        <component class="part"><p>FIRST PART</p></component>
        <component class="part"><p>SECOND PART</p></component>
        <component class="part"><p>THIRD PART</p></component>
        <component class="reference"><p>REFERENCE PART</p></component>
        <component class="panda GHz express"><p>PANDA PART</p></component>
      </permission>
          </foreword></preface>
          <bibliography><references id="_bibliography" obligation="informative" normative="false">
      <title>Bibliography</title>
      <bibitem id="rfc2616" type="standard"> <fetched>2020-03-27</fetched> <title format="text/plain" language="en" script="Latn">Hypertext Transfer Protocol — HTTP/1.1</title> <docidentifier type="IETF">RFC 2616</docidentifier> <docidentifier type="IETF" scope="anchor">RFC2616</docidentifier> 
      <docidentifier type="DOI">DOI 10.17487/RFC2616</docidentifier>
        <date type="published">  <on>1999-06</on> </date> <contributor>  <role type="author"/>  <person>   <name>    <completename language="en">R. Fielding</completename>   </name>   <affiliation>    <organization>     <name>IETF</name>     <abbreviation>IETF</abbreviation>    </organization>   </affiliation>  </person> </contributor> <contributor>  <role type="author"/>  <person>   <name>    <completename language="en">J. Gettys</completename>   </name>   <affiliation>    <organization>     <name>IETF</name>     <abbreviation>IETF</abbreviation>    </organization>   </affiliation>  </person> </contributor> <contributor>  <role type="author"/>  <person>   <name>    <completename language="en">J. Mogul</completename>   </name>   <affiliation>    <organization>     <name>IETF</name>     <abbreviation>IETF</abbreviation>    </organization>   </affiliation>  </person> </contributor> <contributor>  <role type="author"/>  <person>   <name>    <completename language="en">H. Frystyk</completename>   </name>   <affiliation>    <organization>     <name>IETF</name>     <abbreviation>IETF</abbreviation>    </organization>   </affiliation>  </person> </contributor> <contributor>  <role type="author"/>  <person>   <name>    <completename language="en">L. Masinter</completename>   </name>   <affiliation>    <organization>     <name>IETF</name>     <abbreviation>IETF</abbreviation>    </organization>   </affiliation>  </person> </contributor> <contributor>  <role type="author"/>  <person>   <name>    <completename language="en">P. Leach</completename>   </name>   <affiliation>    <organization>     <name>IETF</name>     <abbreviation>IETF</abbreviation>    </organization>   </affiliation>  </person> </contributor> <contributor>  <role type="author"/>  <person>   <name>    <completename language="en">T. Berners-Lee</completename>   </name>   <affiliation>    <organization>     <name>IETF</name>     <abbreviation>IETF</abbreviation>    </organization>   </affiliation>  </person> </contributor> <language>en</language> <script>Latn</script> <abstract format="text/plain" language="en" script="Latn">HTTP has been in use by the World-Wide Web global information initiative since 1990. This specification defines the protocol referred to as “HTTP/1.1”, and is an update to RFC 2068. [STANDARDS-TRACK]</abstract> <series type="main">  <title format="text/plain" language="en" script="Latn">RFC</title>  <number>2616</number> </series> <place>Fremont, CA</place></bibitem>
      </references></bibliography>
          </ogc-standard>
    INPUT

    presxml = <<~OUTPUT
       <ogc-standard xmlns="https://standards.opengeospatial.org/document" type="presentation">
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title id="_" depth="1">Contents</fmt-title>
             </clause>
             <foreword id="A" displayorder="2">
                <title id="_">Preface</title>
                <fmt-title id="_" depth="1">
                   <semx element="title" source="_">Preface</semx>
                </fmt-title>
                <permission model="ogc" autonum="1" original-id="A1" id="_">
                   <fmt-xref-label>
                      <span class="fmt-element-name">Table</span>
                      <semx element="autonum" source="A1">1</semx>
                      <span class="fmt-comma">,</span>
                      <span class="fmt-element-name">Permission</span>
                      <semx element="autonum" source="A1">1</semx>
                      :
                      <tt>
                         <xref style="id" target="A1">
                            <semx element="identifier" source="_">/ogc/recommendation/wfs/2</semx>
                         </xref>
                      </tt>
                   </fmt-xref-label>
                   <title>First</title>
                   <identifier id="_">/ogc/recommendation/wfs/2</identifier>
                   <inherit id="_">/ss/584/2015/level/1</inherit>
                   <inherit id="_">
                      <eref type="inline" bibitemid="rfc2616" citeas="RFC 2616">RFC 2616 (HTTP/1.1)</eref>
                   </inherit>
                   <subject id="_">user</subject>
                   <classification>
                      <tag id="_">control-class</tag>
                      <value id="_">Technical</value>
                   </classification>
                   <classification>
                      <tag id="_">priority</tag>
                      <value id="_">P0</value>
                   </classification>
                   <classification>
                      <tag id="_">family</tag>
                      <value id="_">System and Communications Protection</value>
                   </classification>
                   <classification>
                      <tag id="_">family</tag>
                      <value id="_">System and Communications Protocols</value>
                   </classification>
                   <description id="_">
                      <p original-id="_">
                         I recommend
                         <em>this</em>
                         .
                      </p>
                   </description>
                   <specification exclude="true" type="tabular">
                      <p id="_">This is the object of the recommendation:</p>
                      <table id="A1" unnumbered="true">
                         <tbody>
                            <tr>
                               <td style="text-align: left;">Object</td>
                               <td style="text-align: left;">Value</td>
                               <td style="text-align: left;">Accomplished</td>
                            </tr>
                         </tbody>
                      </table>
                   </specification>
                   <description id="_">
                      <dl>
                         <dt>A</dt>
                         <dd>B</dd>
                         <dt>C</dt>
                         <dd>D</dd>
                      </dl>
                   </description>
                   <measurement-target exclude="false" original-id="_">
                      <p original-id="_">The measurement target shall be measured as:</p>
                      <formula autonum="1" original-id="B">
                         <stem type="AsciiMath">r/1 = 0</stem>
                      </formula>
                   </measurement-target>
                   <verification exclude="false" original-id="_">
                      <p original-id="_">The following code will be run for verification:</p>
                      <sourcecode autonum="2" original-id="_">CoreRoot(success): HttpResponse
             if (success)
             recommendation(label: success-response)
             end
           </sourcecode>
                   </verification>
                   <import exclude="true">
                      <sourcecode id="_" autonum="2">success-response()</sourcecode>
                   </import>
                   <component class="test-purpose" original-id="_">
                      <p>TEST PURPOSE</p>
                   </component>
                   <component class="test-method" original-id="_">
                      <p>TEST METHOD</p>
                   </component>
                   <component class="conditions" original-id="_">
                      <p>CONDITIONS</p>
                   </component>
                   <component class="part" original-id="_">
                      <p>FIRST PART</p>
                   </component>
                   <component class="part" original-id="_">
                      <p>SECOND PART</p>
                   </component>
                   <component class="part" original-id="_">
                      <p>THIRD PART</p>
                   </component>
                   <component class="reference" original-id="_">
                      <p>REFERENCE PART</p>
                   </component>
                   <component class="panda GHz express" original-id="_">
                      <p>PANDA PART</p>
                   </component>
                   <fmt-provision id="_">
                      <table id="A1" type="recommend" class="modspec" autonum="1">
                         <fmt-name id="_">
                            <span class="fmt-caption-label">
                               <span class="fmt-element-name">Table</span>
                               <semx element="autonum" source="A1">1</semx>
                            </span>
                            <span class="fmt-caption-delim"> — </span>
                            <semx element="name" source="_">
                               <span class="fmt-caption-label">
                                  <span class="fmt-element-name">Permission</span>
                                  <semx element="autonum" source="A1">1</semx>
                                  <span class="fmt-caption-delim">: </span>
                                  <semx element="title" source="A1">First</semx>
                               </span>
                            </semx>
                         </fmt-name>
                         <tbody>
                            <tr>
                               <th>Identifier</th>
                               <td>
                                  <tt>
                                     <semx element="identifier" source="_">/ogc/recommendation/wfs/2</semx>
                                  </tt>
                               </td>
                            </tr>
                            <tr>
                               <th>Subject</th>
                               <td>
                                  <semx element="subject" source="_">user</semx>
                               </td>
                            </tr>
                            <tr>
                               <th>Prerequisites</th>
                               <td>
                                  <semx element="inherit" source="_">/ss/584/2015/level/1</semx>
                                  <br/>
                                  <semx element="inherit" source="_">
                                     <eref type="inline" bibitemid="rfc2616" citeas="RFC 2616" id="_">RFC 2616 (HTTP/1.1)</eref>
                                     <semx element="eref" source="_">
                                        <fmt-xref type="inline" target="rfc2616">RFC 2616 (HTTP/1.1)</fmt-xref>
                                     </semx>
                                  </semx>
                               </td>
                            </tr>
                            <tr>
                               <th>
                                  <semx element="tag" source="_">Control-class</semx>
                               </th>
                               <td>
                                  <semx element="value" source="_">Technical</semx>
                               </td>
                            </tr>
                            <tr>
                               <th>
                                  <semx element="tag" source="_">Priority</semx>
                               </th>
                               <td>
                                  <semx element="value" source="_">P0</semx>
                               </td>
                            </tr>
                            <tr>
                               <th>
                                  <semx element="tag" source="_">Family</semx>
                               </th>
                               <td>
                                  <semx element="value" source="_">System and Communications Protection</semx>
                                  <br/>
                                  <semx element="value" source="_">System and Communications Protocols</semx>
                               </td>
                            </tr>
                            <tr>
                               <th>Statement</th>
                               <td>
                                  <semx element="description" source="_">
                                     <p id="_">
                                        I recommend
                                        <em>this</em>
                                        .
                                     </p>
                                  </semx>
                               </td>
                            </tr>
                            <tr>
                               <th>A</th>
                               <td>B</td>
                            </tr>
                            <tr>
                               <th>C</th>
                               <td>D</td>
                            </tr>
                            <tr id="_">
                               <td colspan="2">
                                  <semx element="measurement-target" source="_">
                                     <p id="_">The measurement target shall be measured as:</p>
                                     <formula id="B" autonum="1">
                                        <fmt-name id="_">
                                           <span class="fmt-caption-label">
                                              <span class="fmt-autonum-delim">(</span>
                                              1
                                              <span class="fmt-autonum-delim">)</span>
                                           </span>
                                        </fmt-name>
                                        <fmt-xref-label>
                                           <span class="fmt-element-name">Formula</span>
                                           <span class="fmt-autonum-delim">(</span>
                                           <semx element="autonum" source="B">1</semx>
                                           <span class="fmt-autonum-delim">)</span>
                                        </fmt-xref-label>
                                        <fmt-xref-label container="A">
                                           <span class="fmt-xref-container">
                                              <semx element="foreword" source="A">Preface</semx>
                                           </span>
                                           <span class="fmt-comma">,</span>
                                           <span class="fmt-element-name">Formula</span>
                                           <span class="fmt-autonum-delim">(</span>
                                           <semx element="autonum" source="B">1</semx>
                                           <span class="fmt-autonum-delim">)</span>
                                        </fmt-xref-label>
                                        <stem type="AsciiMath" id="_">r/1 = 0</stem>
                                        <fmt-stem type="AsciiMath">
                                           <semx element="stem" source="_">r/1 = 0</semx>
                                        </fmt-stem>
                                     </formula>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <td colspan="2">
                                  <semx element="verification" source="_">
                                     <p id="_">The following code will be run for verification:</p>
                                     <sourcecode id="_" autonum="2">
                                        CoreRoot(success): HttpResponse if (success) recommendation(label: success-response) end
                                        <fmt-sourcecode id="_" autonum="2">CoreRoot(success): HttpResponse
             if (success)
             recommendation(label: success-response)
             end
           </fmt-sourcecode>
                                     </sourcecode>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <th>Test purpose</th>
                               <td>
                                  <semx element="component" source="_">
                                     <p>TEST PURPOSE</p>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <th>Test method</th>
                               <td>
                                  <semx element="component" source="_">
                                     <p>TEST METHOD</p>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <th>Conditions</th>
                               <td>
                                  <semx element="component" source="_">
                                     <p>CONDITIONS</p>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <th>A</th>
                               <td>
                                  <semx element="component" source="_">
                                     <p>FIRST PART</p>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <th>B</th>
                               <td>
                                  <semx element="component" source="_">
                                     <p>SECOND PART</p>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <th>C</th>
                               <td>
                                  <semx element="component" source="_">
                                     <p>THIRD PART</p>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <th>Reference</th>
                               <td>
                                  <semx element="component" source="_">
                                     <p>REFERENCE PART</p>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <th>Panda GHz express</th>
                               <td>
                                  <semx element="component" source="_">
                                     <p>PANDA PART</p>
                                  </semx>
                               </td>
                            </tr>
                         </tbody>
                      </table>
                   </fmt-provision>
                </permission>
             </foreword>
          </preface>
          <bibliography>
             <references id="_" obligation="informative" normative="false" displayorder="3">
                <title id="_">Bibliography</title>
                <fmt-title id="_" depth="1">
                   <semx element="title" source="_">Bibliography</semx>
                </fmt-title>
                <bibitem id="rfc2616" type="standard">
                   <formattedref>
                      R. FIELDING, J. GETTYS, J. MOGUL, H. FRYSTYK, L. MASINTER, P. LEACH and T. BERNERS-LEE.
                      <em>
                         <span class="stddocTitle">Hypertext Transfer Protocol — HTTP/1.1</span>
                      </em>
                   </formattedref>
                   <fetched/>
                   <title format="text/plain" language="en" script="Latn">Hypertext Transfer Protocol — HTTP/1.1</title>
                   <docidentifier type="metanorma-ordinal">[1]</docidentifier>
                   <docidentifier type="IETF">IETF RFC 2616</docidentifier>
                   <docidentifier type="IETF" scope="anchor">IETF RFC2616</docidentifier>
                   <docidentifier type="DOI">DOI 10.17487/RFC2616</docidentifier>
                   <docidentifier scope="biblio-tag">IETF RFC 2616</docidentifier>
                   <date type="published">
                      <on>1999-06</on>
                   </date>
                   <contributor>
                      <role type="author"/>
                      <person>
                         <name>
                            <completename language="en">R. Fielding</completename>
                         </name>
                         <affiliation>
                            <organization>
                               <name>IETF</name>
                               <abbreviation>IETF</abbreviation>
                            </organization>
                         </affiliation>
                      </person>
                   </contributor>
                   <contributor>
                      <role type="author"/>
                      <person>
                         <name>
                            <completename language="en">J. Gettys</completename>
                         </name>
                         <affiliation>
                            <organization>
                               <name>IETF</name>
                               <abbreviation>IETF</abbreviation>
                            </organization>
                         </affiliation>
                      </person>
                   </contributor>
                   <contributor>
                      <role type="author"/>
                      <person>
                         <name>
                            <completename language="en">J. Mogul</completename>
                         </name>
                         <affiliation>
                            <organization>
                               <name>IETF</name>
                               <abbreviation>IETF</abbreviation>
                            </organization>
                         </affiliation>
                      </person>
                   </contributor>
                   <contributor>
                      <role type="author"/>
                      <person>
                         <name>
                            <completename language="en">H. Frystyk</completename>
                         </name>
                         <affiliation>
                            <organization>
                               <name>IETF</name>
                               <abbreviation>IETF</abbreviation>
                            </organization>
                         </affiliation>
                      </person>
                   </contributor>
                   <contributor>
                      <role type="author"/>
                      <person>
                         <name>
                            <completename language="en">L. Masinter</completename>
                         </name>
                         <affiliation>
                            <organization>
                               <name>IETF</name>
                               <abbreviation>IETF</abbreviation>
                            </organization>
                         </affiliation>
                      </person>
                   </contributor>
                   <contributor>
                      <role type="author"/>
                      <person>
                         <name>
                            <completename language="en">P. Leach</completename>
                         </name>
                         <affiliation>
                            <organization>
                               <name>IETF</name>
                               <abbreviation>IETF</abbreviation>
                            </organization>
                         </affiliation>
                      </person>
                   </contributor>
                   <contributor>
                      <role type="author"/>
                      <person>
                         <name>
                            <completename language="en">T. Berners-Lee</completename>
                         </name>
                         <affiliation>
                            <organization>
                               <name>IETF</name>
                               <abbreviation>IETF</abbreviation>
                            </organization>
                         </affiliation>
                      </person>
                   </contributor>
                   <language>en</language>
                   <script>Latn</script>
                   <abstract format="text/plain" language="en" script="Latn">HTTP has been in use by the World-Wide Web global information initiative since 1990. This specification defines the protocol referred to as “HTTP/1.1”, and is an update to RFC 2068. [STANDARDS-TRACK]</abstract>
                   <series type="main">
                      <title format="text/plain" language="en" script="Latn">RFC</title>
                      <number>2616</number>
                   </series>
                   <place>Fremont, CA</place>
                   <biblio-tag>[1]<tab/><span class="stdpublisher">IETF RFC </span> <span class="stddocNumber">2616</span>,</biblio-tag>
                </bibitem>
             </references>
          </bibliography>
       </ogc-standard>
    OUTPUT


    pres_output = Metanorma::Iso::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
    expect(strip_guid(pres_output
      .gsub(%r{^.*<body}m, "<body")
      .gsub(%r{</body>.*}m, "</body>")))
      .to be_xml_equivalent_to presxml
  end

  it "processes permission verifications" do
    input = <<~INPUT
              <ogc-standard xmlns="https://standards.opengeospatial.org/document">
          <preface>
              <foreword id="A"><title>Preface</title>
          <permission model="ogc" id="A1" type="verification">
          <title>First</title>
        <identifier>/ogc/recommendation/wfs/2</identifier>
        <inherit>/ss/584/2015/level/1</inherit>
        <subject>user</subject>
        <classification> <tag>control-class</tag> <value>Technical</value> </classification><classification> <tag>priority</tag> <value>P0</value> </classification><classification> <tag>family</tag> <value>System and Communications Protection</value> </classification><classification> <tag>family</tag> <value>System and Communications Protocols</value> </classification>
        <description>
          <p id="_">I recommend <em>this</em>.</p>
        </description>
        <specification exclude="true" type="tabular">
          <p id="_">This is the object of the recommendation:</p>
          <table id="_">
            <tbody>
              <tr>
                <td style="text-align: left;">Object</td>
                <td style="text-align: left;">Value</td>
                <td style="text-align: left;">Accomplished</td>
              </tr>
            </tbody>
          </table>
        </specification>
        <description>
        <dl>
        <dt>A</dt><dd>B</dd>
        <dt>C</dt><dd>D</dd>
        </dl>
        </description>
        <measurement-target exclude="false">
          <p id="_">The measurement target shall be measured as:</p>
          <formula id="B">
            <stem type="AsciiMath">r/1 = 0</stem>
          </formula>
        </measurement-target>
        <verification exclude="false">
          <p id="_">The following code will be run for verification:</p>
          <sourcecode id="_">CoreRoot(success): HttpResponse
            if (success)
            recommendation(label: success-response)
            end
          </sourcecode>
        </verification>
        <import exclude="true">
          <sourcecode id="_">success-response()</sourcecode>
        </import>
      </permission>
          </foreword></preface>
          </ogc-standard>
    INPUT

    presxml = <<~OUTPUT
       <ogc-standard xmlns="https://standards.opengeospatial.org/document" type="presentation">
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title id="_" depth="1">Contents</fmt-title>
             </clause>
             <foreword id="A" displayorder="2">
                <title id="_">Preface</title>
                <fmt-title id="_" depth="1">
                   <semx element="title" source="_">Preface</semx>
                </fmt-title>
                <permission model="ogc" type="verification" autonum="1" original-id="A1" id="_">
                   <fmt-xref-label>
                      <span class="fmt-element-name">Table</span>
                      <semx element="autonum" source="A1">1</semx>
                      <span class="fmt-comma">,</span>
                      <span class="fmt-element-name">Conformance test</span>
                      <semx element="autonum" source="A1">1</semx>
                      :
                      <tt>
                         <xref style="id" target="A1">
                            <semx element="identifier" source="_">/ogc/recommendation/wfs/2</semx>
                         </xref>
                      </tt>
                   </fmt-xref-label>
                   <title>First</title>
                   <identifier id="_">/ogc/recommendation/wfs/2</identifier>
                   <inherit id="_">/ss/584/2015/level/1</inherit>
                   <subject id="_">user</subject>
                   <classification>
                      <tag id="_">control-class</tag>
                      <value id="_">Technical</value>
                   </classification>
                   <classification>
                      <tag id="_">priority</tag>
                      <value id="_">P0</value>
                   </classification>
                   <classification>
                      <tag id="_">family</tag>
                      <value id="_">System and Communications Protection</value>
                   </classification>
                   <classification>
                      <tag id="_">family</tag>
                      <value id="_">System and Communications Protocols</value>
                   </classification>
                   <description id="_">
                      <p original-id="_">
                         I recommend
                         <em>this</em>
                         .
                      </p>
                   </description>
                   <specification exclude="true" type="tabular">
                      <p id="_">This is the object of the recommendation:</p>
                      <table id="_" unnumbered="true">
                         <tbody>
                            <tr>
                               <td style="text-align: left;">Object</td>
                               <td style="text-align: left;">Value</td>
                               <td style="text-align: left;">Accomplished</td>
                            </tr>
                         </tbody>
                      </table>
                   </specification>
                   <description id="_">
                      <dl>
                         <dt>A</dt>
                         <dd>B</dd>
                         <dt>C</dt>
                         <dd>D</dd>
                      </dl>
                   </description>
                   <measurement-target exclude="false" original-id="_">
                      <p original-id="_">The measurement target shall be measured as:</p>
                      <formula autonum="1" original-id="B">
                         <stem type="AsciiMath">r/1 = 0</stem>
                      </formula>
                   </measurement-target>
                   <verification exclude="false" original-id="_">
                      <p original-id="_">The following code will be run for verification:</p>
                      <sourcecode autonum="2" original-id="_">CoreRoot(success): HttpResponse
             if (success)
             recommendation(label: success-response)
             end
           </sourcecode>
                   </verification>
                   <import exclude="true">
                      <sourcecode id="_" autonum="2">success-response()</sourcecode>
                   </import>
                   <fmt-provision id="_">
                      <table id="A1" type="recommendtest" class="modspec" autonum="1">
                         <fmt-name id="_">
                            <span class="fmt-caption-label">
                               <span class="fmt-element-name">Table</span>
                               <semx element="autonum" source="A1">1</semx>
                            </span>
                            <span class="fmt-caption-delim"> — </span>
                            <semx element="name" source="_">
                               <span class="fmt-caption-label">
                                  <span class="fmt-element-name">Conformance test</span>
                                  <semx element="autonum" source="A1">1</semx>
                                  <span class="fmt-caption-delim">: </span>
                                  <semx element="title" source="A1">First</semx>
                               </span>
                            </semx>
                         </fmt-name>
                         <tbody>
                            <tr>
                               <th>Identifier</th>
                               <td>
                                  <tt>
                                     <semx element="identifier" source="_">/ogc/recommendation/wfs/2</semx>
                                  </tt>
                               </td>
                            </tr>
                            <tr>
                               <th>Subject</th>
                               <td>
                                  <semx element="subject" source="_">user</semx>
                               </td>
                            </tr>
                            <tr>
                               <th>Prerequisite</th>
                               <td>
                                  <semx element="inherit" source="_">/ss/584/2015/level/1</semx>
                               </td>
                            </tr>
                            <tr>
                               <th>
                                  <semx element="tag" source="_">Control-class</semx>
                               </th>
                               <td>
                                  <semx element="value" source="_">Technical</semx>
                               </td>
                            </tr>
                            <tr>
                               <th>
                                  <semx element="tag" source="_">Priority</semx>
                               </th>
                               <td>
                                  <semx element="value" source="_">P0</semx>
                               </td>
                            </tr>
                            <tr>
                               <th>
                                  <semx element="tag" source="_">Family</semx>
                               </th>
                               <td>
                                  <semx element="value" source="_">System and Communications Protection</semx>
                                  <br/>
                                  <semx element="value" source="_">System and Communications Protocols</semx>
                               </td>
                            </tr>
                            <tr>
                               <th>Description</th>
                               <td>
                                  <semx element="description" source="_">
                                     <p id="_">
                                        I recommend
                                        <em>this</em>
                                        .
                                     </p>
                                  </semx>
                               </td>
                            </tr>
                            <tr>
                               <th>A</th>
                               <td>B</td>
                            </tr>
                            <tr>
                               <th>C</th>
                               <td>D</td>
                            </tr>
                            <tr id="_">
                               <td colspan="2">
                                  <semx element="measurement-target" source="_">
                                     <p id="_">The measurement target shall be measured as:</p>
                                     <formula id="B" autonum="1">
                                        <fmt-name id="_">
                                           <span class="fmt-caption-label">
                                              <span class="fmt-autonum-delim">(</span>
                                              1
                                              <span class="fmt-autonum-delim">)</span>
                                           </span>
                                        </fmt-name>
                                        <fmt-xref-label>
                                           <span class="fmt-element-name">Formula</span>
                                           <span class="fmt-autonum-delim">(</span>
                                           <semx element="autonum" source="B">1</semx>
                                           <span class="fmt-autonum-delim">)</span>
                                        </fmt-xref-label>
                                        <fmt-xref-label container="A">
                                           <span class="fmt-xref-container">
                                              <semx element="foreword" source="A">Preface</semx>
                                           </span>
                                           <span class="fmt-comma">,</span>
                                           <span class="fmt-element-name">Formula</span>
                                           <span class="fmt-autonum-delim">(</span>
                                           <semx element="autonum" source="B">1</semx>
                                           <span class="fmt-autonum-delim">)</span>
                                        </fmt-xref-label>
                                        <stem type="AsciiMath" id="_">r/1 = 0</stem>
                                        <fmt-stem type="AsciiMath">
                                           <semx element="stem" source="_">r/1 = 0</semx>
                                        </fmt-stem>
                                     </formula>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <td colspan="2">
                                  <semx element="verification" source="_">
                                     <p id="_">The following code will be run for verification:</p>
                                     <sourcecode id="_" autonum="2">
                                        CoreRoot(success): HttpResponse if (success) recommendation(label: success-response) end
                                        <fmt-sourcecode id="_" autonum="2">CoreRoot(success): HttpResponse
             if (success)
             recommendation(label: success-response)
             end
           </fmt-sourcecode>
                                     </sourcecode>
                                  </semx>
                               </td>
                            </tr>
                         </tbody>
                      </table>
                   </fmt-provision>
                </permission>
             </foreword>
          </preface>
       </ogc-standard>
    OUTPUT

    expect(strip_guid(Metanorma::Iso::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
  .gsub(%r{^.*<body}m, "<body")
  .gsub(%r{</body>.*}m, "</body>")))
      .to be_xml_equivalent_to presxml
  end

  it "processes requirements" do
    input = <<~INPUT
                <ogc-standard xmlns="https://standards.opengeospatial.org/document">
          <preface><foreword id="A0"><title>Preface</title>
          <requirement model="ogc" id="A">
        <title>A New Requirement</title>
        <identifier>/ogc/recommendation/wfs/2</identifier>
        <inherit>/ss/584/2015/level/1</inherit>
        <subject>user</subject>
        <description>
          <p id="_">I recommend <em>this</em>.</p>
        </description>
        <specification exclude="true" type="tabular" keep-with-next="true" keep-lines-together="true">
          <p id="_">This is the object of the recommendation:</p>
          <table id="_">
            <tbody>
              <tr>
                <td style="text-align: left;">Object</td>
                <td style="text-align: left;">Value</td>
              </tr>
              <tr>
                <td style="text-align: left;">Mission</td>
                <td style="text-align: left;">Accomplished</td>
              </tr>
            </tbody>
          </table>
        </specification>
        <description>
          <p id="_">As for the measurement targets,</p>
        </description>
        <measurement-target exclude="false">
          <p id="_">The measurement target shall be measured as:</p>
          <formula id="B">
            <stem type="AsciiMath">r/1 = 0</stem>
          </formula>
        </measurement-target>
        <verification exclude="false">
          <p id="_">The following code will be run for verification:</p>
          <sourcecode id="_">CoreRoot(success): HttpResponse
            if (success)
            recommendation(label: success-response)
            end
          </sourcecode>
        </verification>
        <import exclude="true">
          <sourcecode id="_">success-response()</sourcecode>
        </import>
      </requirement>
          </foreword></preface>
          </ogc-standard>
    INPUT

    presxml = <<~OUTPUT
       <ogc-standard xmlns="https://standards.opengeospatial.org/document" type="presentation">
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title depth="1" id="_">Contents</fmt-title>
             </clause>
             <foreword id="A0" displayorder="2">
                <title id="_">Preface</title>
                <fmt-title depth="1" id="_">
                   <semx element="title" source="_">Preface</semx>
                </fmt-title>
                <requirement model="ogc" autonum="1" original-id="A" id="_">
                   <fmt-xref-label>
                      <span class="fmt-element-name">Table</span>
                      <semx element="autonum" source="A">1</semx>
                      <span class="fmt-comma">,</span>
                      <span class="fmt-element-name">Requirement</span>
                      <semx element="autonum" source="A">1</semx>
                      :
                      <tt>
                         <xref style="id" target="A">
                            <semx element="identifier" source="_">/ogc/recommendation/wfs/2</semx>
                         </xref>
                      </tt>
                   </fmt-xref-label>
                   <title>A New Requirement</title>
                   <identifier id="_">/ogc/recommendation/wfs/2</identifier>
                   <inherit id="_">/ss/584/2015/level/1</inherit>
                   <subject id="_">user</subject>
                   <description id="_">
                      <p original-id="_">
                         I recommend
                         <em>this</em>
                         .
                      </p>
                   </description>
                   <specification exclude="true" type="tabular" keep-with-next="true" keep-lines-together="true">
                      <p id="_">This is the object of the recommendation:</p>
                      <table id="_" unnumbered="true">
                         <tbody>
                            <tr>
                               <td style="text-align: left;">Object</td>
                               <td style="text-align: left;">Value</td>
                            </tr>
                            <tr>
                               <td style="text-align: left;">Mission</td>
                               <td style="text-align: left;">Accomplished</td>
                            </tr>
                         </tbody>
                      </table>
                   </specification>
                   <description id="_">
                      <p original-id="_">As for the measurement targets,</p>
                   </description>
                   <measurement-target exclude="false" original-id="_">
                      <p original-id="_">The measurement target shall be measured as:</p>
                      <formula autonum="1" original-id="B">
                         <stem type="AsciiMath">r/1 = 0</stem>
                      </formula>
                   </measurement-target>
                   <verification exclude="false" original-id="_">
                      <p original-id="_">The following code will be run for verification:</p>
                      <sourcecode autonum="2" original-id="_">CoreRoot(success): HttpResponse
             if (success)
             recommendation(label: success-response)
             end
           </sourcecode>
                   </verification>
                   <import exclude="true">
                      <sourcecode id="_" autonum="2">success-response()</sourcecode>
                   </import>
                   <fmt-provision id="_">
                      <table id="A" type="recommend" class="modspec" autonum="1">
                         <fmt-name id="_">
                            <span class="fmt-caption-label">
                               <span class="fmt-element-name">Table</span>
                               <semx element="autonum" source="A">1</semx>
                            </span>
                            <span class="fmt-caption-delim"> — </span>
                            <semx element="name" source="_">
                               <span class="fmt-caption-label">
                                  <span class="fmt-element-name">Requirement</span>
                                  <semx element="autonum" source="A">1</semx>
                                  <span class="fmt-caption-delim">: </span>
                                  <semx element="title" source="A">A New Requirement</semx>
                               </span>
                            </semx>
                         </fmt-name>
                         <tbody>
                            <tr>
                               <th>Identifier</th>
                               <td>
                                  <tt>
                                     <semx element="identifier" source="_">/ogc/recommendation/wfs/2</semx>
                                  </tt>
                               </td>
                            </tr>
                            <tr>
                               <th>Subject</th>
                               <td>
                                  <semx element="subject" source="_">user</semx>
                               </td>
                            </tr>
                            <tr>
                               <th>Prerequisite</th>
                               <td>
                                  <semx element="inherit" source="_">/ss/584/2015/level/1</semx>
                               </td>
                            </tr>
                            <tr>
                               <th>Statements</th>
                               <td>
                                  <semx element="description" source="_">
                                     <p id="_">
                                        I recommend
                                        <em>this</em>
                                        .
                                     </p>
                                  </semx>
                                  <br/>
                                  <semx element="description" source="_">
                                     <p id="_">As for the measurement targets,</p>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <td colspan="2">
                                  <semx element="measurement-target" source="_">
                                     <p id="_">The measurement target shall be measured as:</p>
                                     <formula id="B" autonum="1">
                                        <fmt-name id="_">
                                           <span class="fmt-caption-label">
                                              <span class="fmt-autonum-delim">(</span>
                                              1
                                              <span class="fmt-autonum-delim">)</span>
                                           </span>
                                        </fmt-name>
                                        <fmt-xref-label>
                                           <span class="fmt-element-name">Formula</span>
                                           <span class="fmt-autonum-delim">(</span>
                                           <semx element="autonum" source="B">1</semx>
                                           <span class="fmt-autonum-delim">)</span>
                                        </fmt-xref-label>
                                        <fmt-xref-label container="A0">
                                           <span class="fmt-xref-container">
                                              <semx element="foreword" source="A0">Preface</semx>
                                           </span>
                                           <span class="fmt-comma">,</span>
                                           <span class="fmt-element-name">Formula</span>
                                           <span class="fmt-autonum-delim">(</span>
                                           <semx element="autonum" source="B">1</semx>
                                           <span class="fmt-autonum-delim">)</span>
                                        </fmt-xref-label>
                                        <stem type="AsciiMath" id="_">r/1 = 0</stem>
                                        <fmt-stem type="AsciiMath">
                                           <semx element="stem" source="_">r/1 = 0</semx>
                                        </fmt-stem>
                                     </formula>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <td colspan="2">
                                  <semx element="verification" source="_">
                                     <p id="_">The following code will be run for verification:</p>
                                     <sourcecode id="_" autonum="2">
                                        CoreRoot(success): HttpResponse if (success) recommendation(label: success-response) end
                                        <fmt-sourcecode autonum="2" id="_">CoreRoot(success): HttpResponse
             if (success)
             recommendation(label: success-response)
             end
           </fmt-sourcecode>
                                     </sourcecode>
                                  </semx>
                               </td>
                            </tr>
                         </tbody>
                      </table>
                   </fmt-provision>
                </requirement>
             </foreword>
          </preface>
       </ogc-standard>
    OUTPUT

        expect(strip_guid(Metanorma::Iso::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input, true)
      .gsub(%r{^.*<body}m, "<body")
      .gsub(%r{</body>.*}m, "</body>")))
      .to be_xml_equivalent_to presxml

    presxml = <<~OUTPUT
       <ogc-standard xmlns="https://standards.opengeospatial.org/document" type="presentation">
          <preface>
             <clause type="toc" id="_" displayorder="1">
                <fmt-title depth="1" id="_">Contents</fmt-title>
             </clause>
             <foreword id="A0" displayorder="2">
                <title id="_">Preface</title>
                <fmt-title depth="1" id="_">
                   <semx element="title" source="_">Preface</semx>
                </fmt-title>
                <requirement unnumbered="true" model="ogc" original-id="A" id="_">
                   <title>A New Requirement</title>
                   <identifier id="_">/ogc/recommendation/wfs/2</identifier>
                   <inherit id="_">/ss/584/2015/level/1</inherit>
                   <subject id="_">user</subject>
                   <description id="_">
                      <p original-id="_">
                         I recommend
                         <em>this</em>
                         .
                      </p>
                   </description>
                   <specification exclude="true" type="tabular" keep-with-next="true" keep-lines-together="true">
                      <p id="_">This is the object of the recommendation:</p>
                      <table id="_" unnumbered="true">
                         <tbody>
                            <tr>
                               <td style="text-align: left;">Object</td>
                               <td style="text-align: left;">Value</td>
                            </tr>
                            <tr>
                               <td style="text-align: left;">Mission</td>
                               <td style="text-align: left;">Accomplished</td>
                            </tr>
                         </tbody>
                      </table>
                   </specification>
                   <description id="_">
                      <p original-id="_">As for the measurement targets,</p>
                   </description>
                   <measurement-target exclude="false" original-id="_">
                      <p original-id="_">The measurement target shall be measured as:</p>
                      <formula autonum="1" original-id="B">
                         <stem type="AsciiMath">r/1 = 0</stem>
                      </formula>
                   </measurement-target>
                   <verification exclude="false" original-id="_">
                      <p original-id="_">The following code will be run for verification:</p>
                      <sourcecode autonum="2" original-id="_">CoreRoot(success): HttpResponse
             if (success)
             recommendation(label: success-response)
             end
           </sourcecode>
                   </verification>
                   <import exclude="true">
                      <sourcecode id="_" autonum="2">success-response()</sourcecode>
                   </import>
                   <fmt-provision id="_">
                      <table id="A" unnumbered="true" type="recommend" class="modspec">
                         <fmt-name id="_">
                            <span class="fmt-caption-label">
                               <span class="fmt-element-name">Table</span>
                            </span>
                            <span class="fmt-caption-delim"> — </span>
                            <semx element="name" source="_">
                               <span class="fmt-caption-label">
                                  <span class="fmt-autonum-delim">(</span>
                                  1
                                  <span class="fmt-autonum-delim">)</span>
                               </span>
                            </semx>
                         </fmt-name>
                         <fmt-xref-label>
                            <span class="fmt-element-name">Table</span>
                            <semx element="autonum" source="A">(??)</semx>
                            <span class="fmt-comma">,</span>
                            <span class="fmt-element-name">Requirement</span>
                            <semx element="autonum" source="A">(??)</semx>
                         </fmt-xref-label>
                         <tbody>
                            <tr>
                               <th>Identifier</th>
                               <td>
                                  <tt>
                                     <semx element="identifier" source="_">/ogc/recommendation/wfs/2</semx>
                                  </tt>
                               </td>
                            </tr>
                            <tr>
                               <th>Subject</th>
                               <td>
                                  <semx element="subject" source="_">user</semx>
                               </td>
                            </tr>
                            <tr>
                               <th>Prerequisite</th>
                               <td>
                                  <semx element="inherit" source="_">/ss/584/2015/level/1</semx>
                               </td>
                            </tr>
                            <tr>
                               <th>Statements</th>
                               <td>
                                  <semx element="description" source="_">
                                     <p id="_">
                                        I recommend
                                        <em>this</em>
                                        .
                                     </p>
                                  </semx>
                                  <br/>
                                  <semx element="description" source="_">
                                     <p id="_">As for the measurement targets,</p>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <td colspan="2">
                                  <semx element="measurement-target" source="_">
                                     <p id="_">The measurement target shall be measured as:</p>
                                     <formula id="B" autonum="1">
                                        <fmt-xref-label>
                                           <span class="fmt-element-name">Formula</span>
                                           <span class="fmt-autonum-delim">(</span>
                                           <semx element="autonum" source="B">1</semx>
                                           <span class="fmt-autonum-delim">)</span>
                                        </fmt-xref-label>
                                        <fmt-xref-label container="A0">
                                           <span class="fmt-xref-container">
                                              <semx element="foreword" source="A0">Preface</semx>
                                           </span>
                                           <span class="fmt-comma">,</span>
                                           <span class="fmt-element-name">Formula</span>
                                           <span class="fmt-autonum-delim">(</span>
                                           <semx element="autonum" source="B">1</semx>
                                           <span class="fmt-autonum-delim">)</span>
                                        </fmt-xref-label>
                                        <stem type="AsciiMath" id="_">r/1 = 0</stem>
                                        <fmt-stem type="AsciiMath">
                                           <semx element="stem" source="_">r/1 = 0</semx>
                                        </fmt-stem>
                                     </formula>
                                  </semx>
                               </td>
                            </tr>
                            <tr id="_">
                               <td colspan="2">
                                  <semx element="verification" source="_">
                                     <p id="_">The following code will be run for verification:</p>
                                     <sourcecode id="_" autonum="2">
                                        CoreRoot(success): HttpResponse if (success) recommendation(label: success-response) end
                                        <fmt-sourcecode autonum="2" id="_">CoreRoot(success): HttpResponse
             if (success)
             recommendation(label: success-response)
             end
           </fmt-sourcecode>
                                     </sourcecode>
                                  </semx>
                               </td>
                            </tr>
                         </tbody>
                      </table>
                   </fmt-provision>
                </requirement>
             </foreword>
          </preface>
       </ogc-standard>
    OUTPUT

    expect(strip_guid(Metanorma::Iso::Presentation::XMLConvert
      .new(presxml_options)
      .convert("test", input.sub("<requirement ", "<requirement unnumbered='true' "), true)
      .gsub(%r{^.*<body}m, "<body")
      .gsub(%r{</body>.*}m, "</body>")))
      .to be_xml_equivalent_to presxml
  end

  it "processes recommendations" do
    input = <<~INPUT
      <ogc-standard xmlns="https://standards.opengeospatial.org/document">
          <preface><foreword id="A"><title>Preface</title>
          <recommendation model="ogc" id="B">
          <title>First</title>
        <identifier>/ogc/recommendation/wfs/2</identifier>
        <inherit>/ss/584/2015/level/1</inherit>
        <subject>user</subject>
        <description>
          <p id="_">I recommend <em>this</em>.</p>
        </description>
        <specification exclude="true" type="tabular">
          <p id="_">This is the object of the recommendation:</p>
          <table id="_">
            <tbody>
              <tr>
                <td style="text-align: left;">Object</td>
                <td style="text-align: left;">Value</td>
              </tr>
              <tr>
                <td style="text-align: left;">Mission</td>
                <td style="text-align: left;">Accomplished</td>
              </tr>
            </tbody>
          </table>
        </specification>
        <description>
          <p id="_">As for the measurement targets,</p>
        </description>
        <measurement-target exclude="false">
          <p id="_">The measurement target shall be measured as:</p>
          <formula id="C">
            <stem type="AsciiMath">r/1 = 0</stem>
          </formula>
        </measurement-target>
        <verification exclude="false">
          <p id="_">The following code will be run for verification:</p>
          <sourcecode id="_">CoreRoot(success): HttpResponse
            if (success)
            recommendation(label: success-response)
            end
          </sourcecode>
        </verification>
        <import exclude="true">
          <sourcecode id="_">success-response()</sourcecode>
        </import>
      </recommendation>
          </foreword></preface>
          </ogc-standard>
    INPUT

    presxml = <<~OUTPUT
        <ogc-standard xmlns="https://standards.opengeospatial.org/document" type="presentation">
           <preface>
              <clause type="toc" id="_" displayorder="1">
                 <fmt-title id="_" depth="1">Contents</fmt-title>
              </clause>
              <foreword id="A" displayorder="2">
                 <title id="_">Preface</title>
                 <fmt-title id="_" depth="1">
                    <semx element="title" source="_">Preface</semx>
                 </fmt-title>
                 <recommendation model="ogc" autonum="1" original-id="B" id="_">
                    <fmt-xref-label>
                       <span class="fmt-element-name">Table</span>
                       <semx element="autonum" source="B">1</semx>
                       <span class="fmt-comma">,</span>
                       <span class="fmt-element-name">Recommendation</span>
                       <semx element="autonum" source="B">1</semx>
                       :
                       <tt>
                          <xref style="id" target="B">
                             <semx element="identifier" source="_">/ogc/recommendation/wfs/2</semx>
                          </xref>
                       </tt>
                    </fmt-xref-label>
                    <title>First</title>
                    <identifier id="_">/ogc/recommendation/wfs/2</identifier>
                    <inherit id="_">/ss/584/2015/level/1</inherit>
                    <subject id="_">user</subject>
                    <description id="_">
                       <p original-id="_">
                          I recommend
                          <em>this</em>
                          .
                       </p>
                    </description>
                    <specification exclude="true" type="tabular">
                       <p id="_">This is the object of the recommendation:</p>
                       <table id="_" unnumbered="true">
                          <tbody>
                             <tr>
                                <td style="text-align: left;">Object</td>
                                <td style="text-align: left;">Value</td>
                             </tr>
                             <tr>
                                <td style="text-align: left;">Mission</td>
                                <td style="text-align: left;">Accomplished</td>
                             </tr>
                          </tbody>
                       </table>
                    </specification>
                    <description id="_">
                       <p original-id="_">As for the measurement targets,</p>
                    </description>
                    <measurement-target exclude="false" original-id="_">
                       <p original-id="_">The measurement target shall be measured as:</p>
                       <formula autonum="1" original-id="C">
                          <stem type="AsciiMath">r/1 = 0</stem>
                       </formula>
                    </measurement-target>
                    <verification exclude="false" original-id="_">
                       <p original-id="_">The following code will be run for verification:</p>
                       <sourcecode autonum="2" original-id="_">CoreRoot(success): HttpResponse
              if (success)
              recommendation(label: success-response)
              end
            </sourcecode>
                    </verification>
                    <import exclude="true">
                       <sourcecode id="_" autonum="2">success-response()</sourcecode>
                    </import>
                    <fmt-provision id="_">
                       <table id="B" type="recommend" class="modspec" autonum="1">
                          <fmt-name id="_">
                             <span class="fmt-caption-label">
                                <span class="fmt-element-name">Table</span>
                                <semx element="autonum" source="B">1</semx>
                             </span>
                             <span class="fmt-caption-delim"> — </span>
                             <semx element="name" source="_">
                                <span class="fmt-caption-label">
                                   <span class="fmt-element-name">Recommendation</span>
                                   <semx element="autonum" source="B">1</semx>
                                   <span class="fmt-caption-delim">: </span>
                                   <semx element="title" source="B">First</semx>
                                </span>
                             </semx>
                          </fmt-name>
                          <tbody>
                             <tr>
                                <th>Identifier</th>
                                <td>
                                   <tt>
                                      <semx element="identifier" source="_">/ogc/recommendation/wfs/2</semx>
                                   </tt>
                                </td>
                             </tr>
                             <tr>
                                <th>Subject</th>
                                <td>
                                   <semx element="subject" source="_">user</semx>
                                </td>
                             </tr>
                             <tr>
                                <th>Prerequisite</th>
                                <td>
                                   <semx element="inherit" source="_">/ss/584/2015/level/1</semx>
                                </td>
                             </tr>
                             <tr>
                                <th>Statements</th>
                                <td>
                                   <semx element="description" source="_">
                                      <p id="_">
                                         I recommend
                                         <em>this</em>
                                         .
                                      </p>
                                   </semx>
                                   <br/>
                                   <semx element="description" source="_">
                                      <p id="_">As for the measurement targets,</p>
                                   </semx>
                                </td>
                             </tr>
                             <tr id="_">
                                <td colspan="2">
                                   <semx element="measurement-target" source="_">
                                      <p id="_">The measurement target shall be measured as:</p>
                                      <formula id="C" autonum="1">
                                         <fmt-name id="_">
                                            <span class="fmt-caption-label">
                                               <span class="fmt-autonum-delim">(</span>
                                               1
                                               <span class="fmt-autonum-delim">)</span>
                                            </span>
                                         </fmt-name>
                                         <fmt-xref-label>
                                            <span class="fmt-element-name">Formula</span>
                                            <span class="fmt-autonum-delim">(</span>
                                            <semx element="autonum" source="C">1</semx>
                                            <span class="fmt-autonum-delim">)</span>
                                         </fmt-xref-label>
                                         <fmt-xref-label container="A">
                                            <span class="fmt-xref-container">
                                               <semx element="foreword" source="A">Preface</semx>
                                            </span>
                                            <span class="fmt-comma">,</span>
                                            <span class="fmt-element-name">Formula</span>
                                            <span class="fmt-autonum-delim">(</span>
                                            <semx element="autonum" source="C">1</semx>
                                            <span class="fmt-autonum-delim">)</span>
                                         </fmt-xref-label>
                                         <stem type="AsciiMath" id="_">r/1 = 0</stem>
                                         <fmt-stem type="AsciiMath">
                                            <semx element="stem" source="_">r/1 = 0</semx>
                                         </fmt-stem>
                                      </formula>
                                   </semx>
                                </td>
                             </tr>
                             <tr id="_">
                                <td colspan="2">
                                   <semx element="verification" source="_">
                                      <p id="_">The following code will be run for verification:</p>
                                      <sourcecode id="_" autonum="2">
                                         CoreRoot(success): HttpResponse if (success) recommendation(label: success-response) end
                                         <fmt-sourcecode id="_" autonum="2">CoreRoot(success): HttpResponse
              if (success)
              recommendation(label: success-response)
              end
            </fmt-sourcecode>
                                      </sourcecode>
                                   </semx>
                                </td>
                             </tr>
                          </tbody>
                       </table>
                    </fmt-provision>
                 </recommendation>
              </foreword>
           </preface>
        </ogc-standard>
    OUTPUT

    expect(strip_guid(Metanorma::Iso::Presentation::XMLConvert.new(presxml_options)
      .convert("test", input, true)
      .gsub(%r{^.*<body}m, "<body")
      .gsub(%r{</body>.*}m, "</body>")))
      .to be_xml_equivalent_to presxml
  end
end
