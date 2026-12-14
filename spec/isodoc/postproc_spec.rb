require "spec_helper"
require "fileutils"

WORD_HTML_CSS = {
  wordstylesheet: "spec/assets/word.css",
  htmlstylesheet: "spec/assets/html.css",
}.freeze

WORD_HTML_CSS_SUBDIR = {
  wordstylesheet: "word.css",
  htmlstylesheet: "html.css",
}.freeze

WORD_HTML_CSS_HEADER_HTML = {
  wordstylesheet: "spec/assets/word.css",
  htmlstylesheet: "spec/assets/html.css",
  header: "spec/assets/header.html",
}.freeze

WORD_HTML_CSS_WORDINTRO = {
  wordstylesheet: "spec/assets/word.css",
  htmlstylesheet: "spec/assets/html.css",
  wordintropage: "spec/assets/wordintro.html",
}.freeze

RSpec.describe IsoDoc do

  it "generates Word output docs with null configuration" do
    FileUtils.rm_rf "test.doc"
    IsoDoc::Iso::WordConvert
      .new(WORD_HTML_CSS.dup)
      .convert("test", <<~INPUT, false)
        <iso-standard xmlns="http://riboseinc.com/isoxml">
          <preface>
            <foreword>
              <note>
                <p id="_f06fd0d1-a203-4f3d-a515-0bdba0f8d83f">These results are based on a study carried out on three different types of kernel.</p>
              </note>
            </foreword>
          </preface>
        </iso-standard>
      INPUT
    expect(File.exist?("test.doc")).to be true
    word = File.read("test.doc", encoding: "UTF-8")
    expect(word).to match(/<style>/)
  end

  it "generates Word output docs with null configuration from file" do
    FileUtils.rm_rf "test.doc"
    IsoDoc::Iso::WordConvert
      .new(WORD_HTML_CSS_SUBDIR.dup)
      .convert("spec/assets/iso.xml", nil, false)
    expect(File.exist?("spec/assets/iso.doc")).to be true
    word = File.read("spec/assets/iso.doc", encoding: "UTF-8")
    expect(word).to match(/<w:WordDocument>/)
    expect(word).to match(/<style>/)
  end

  it "generates Pdf output docs with null configuration from file" do
    FileUtils.rm_rf "spec/assets/iso.pdf"
    mock_pdf
    IsoDoc::Iso::PdfConvert
      .new(WORD_HTML_CSS.dup)
      .convert("spec/assets/iso.xml", nil, false)
    expect(File.exist?("spec/assets/iso.pdf")).to be true
  end

  it "populates Word template with terms reference labels" do
    FileUtils.rm_rf "test.doc"
    IsoDoc::Iso::WordConvert
      .new(WORD_HTML_CSS.dup)
      .convert("test", <<~INPUT, false)
        <iso-standard xmlns="http://riboseinc.com/isoxml">
          <sections>
            <terms id="_terms_and_definitions" obligation="normative" displayorder="1">
              <fmt-title id="_">1
                <tab/>
                Terms and Definitions</fmt-title>
              <term id="paddy1">
                <fmt-name id="_">1.1</fmt-name>
                <fmt-preferred><p>paddy</p></fmt-preferred>
                <fmt-definition id="_">
                  <p id="_eb29b35e-123e-4d1c-b50b-2714d41e747f">rice retaining its husk after threshing</p>
                </fmt-definition>
                <fmt-termsource status="modified">[SOURCE:
                  <fmt-origin bibitemid="ISO7301" citeas="ISO 7301:2011" type="inline"><locality type="clause">
                      <referenceFrom>3.1</referenceFrom></locality>ISO 7301:2011, 3.1</fmt-origin>, modified &#x2013;
                    The term &quot;cargo rice&quot; is shown as deprecated, and Note 1 to entry is not included here]
                </fmt-termsource>
              </term>
            </terms>
          </sections>
        </iso-standard>
      INPUT

    word = File.read("test.doc", encoding: "UTF-8")
      .sub(/^.*<div class="WordSection3">/m, '<div class="WordSection3">')
      .sub(%r{<br[^>]*>\s*<div class="colophon".*$}m, "")

    expect(word).to be_xml_equivalent_to <<~OUTPUT
      <div class='WordSection3'>
         <div>
           <a name='_terms_and_definitions' id='_terms_and_definitions'/>
           <h1>
             1
             <span style='mso-tab-count:1'>&#xA0; </span>
              Terms and Definitions
           </h1>
           <p class='TermNum'>
             <a name='paddy1' id='paddy1'/>
             1.1
           </p>
           <p class='Terms' style='text-align:left;'>paddy</p>
           <p class='Definition' style='margin-top:12.0pt;'>
             <a name='_eb29b35e-123e-4d1c-b50b-2714d41e747f' id='_eb29b35e-123e-4d1c-b50b-2714d41e747f'/>
             rice retaining its husk after threshing
           </p>
           <p class='Source'>
             [SOURCE: ISO 7301:2011, 3.1, modified &#x2013; The term "cargo rice" is shown as deprecated, and Note
             1 to entry is not included here]
           </p>
         </div>
       </div>
    OUTPUT
  end

  it "populates Word header" do
    FileUtils.rm_rf "test.doc"
    IsoDoc::Iso::WordConvert
      .new(WORD_HTML_CSS_HEADER_HTML.dup)
      .convert("test", <<~INPUT, false)
        <iso-standard xmlns="http://riboseinc.com/isoxml">
          <bibdata type="article">
            <docidentifier>
              <project-number part="1">1000</project-number>
            </docidentifier>
          </bibdata>
        </iso-standard>
      INPUT
    word = File.read("test.doc", encoding: "UTF-8")
    expect(word).to include('Content-Disposition: inline; filename="header.html"')
  end

  it "populates Word ToC" do
    FileUtils.rm_rf "test.doc"
    IsoDoc::Iso::WordConvert
      .new(WORD_HTML_CSS_WORDINTRO.dup)
      .convert("test", <<~INPUT, false)
        <iso-standard xmlns="http://riboseinc.com/isoxml">
          <bibdata><contributor><role type="publisher"/><organization><name>International Organization for Standardization</name><abbreviation>ISO</abbreviation></organization></contributor></bibdata>
          <metanorma-extension>
            <presentation-metadata>
              <toc-heading-levels>3</toc-heading-levels>
            </presentation-metadata>
            <presentation-metadata>
              <html-toc-heading-levels>2</html-toc-heading-levels>
              <value>2</value>
            </presentation-metadata>
            <presentation-metadata>
              <doc-toc-heading-levels>3</doc-toc-heading-levels>
            </presentation-metadata>
          </metanorma-extension>
                  <sections>
                    <clause id="A" inline-header="false" obligation="normative" displayorder="1">
                      <fmt-title id="_">1
                        <tab/>
                        Clause 4</fmt-title>
                      <clause id="N" inline-header="false" obligation="normative">
                        <fmt-title id="_">1.1
                          <tab/>
                          Introduction
                          <bookmark id="Q"/>
                          to this
                          <fn reference="1" id="F1">
                            <p id="_ff27c067-2785-4551-96cf-0a73530ff1e6">Formerly denoted as 15 % (m/m).</p><fmt-fn-label><semx source="F1">1</semx></fmt-fn-label></fn>
                        </fmt-title>
                      </clause>
                      <clause id="O" inline-header="false" obligation="normative">
                        <fmt-title id="_">1.2
                          <tab/>
                          Clause 4.2</fmt-title>
                        <p>A
                          <fn reference="1" id="F2">
                            <p id="_ff27c067-2785-4551-96cf-0a73530ff1e6">Formerly denoted as 15 % (m/m).</p><fmt-fn-label><semx source="F2">1</semx></fmt-fn-label></fn>
                        </p>
                      </clause>
                    </clause>
                  </sections>
                  <annex id="AA" displayorder="2"><fmt-title id="_">Annex First</fmt-title></annex>
                </iso-standard>
      INPUT

    word = File.read("test.doc", encoding: "UTF-8")
      .sub(/^.*An empty word intro page\./m, "")
      .sub(%r{</div>.*$}m, "</div>")
      .gsub("<o:p>&#xA0;</o:p>", "")

    expect("<div>#{word.gsub(/_Toc\d\d+/, '_Toc')}")
      .to be_xml_equivalent_to <<~'OUTPUT'
            <div>
          <p class="MsoToc1">
            <span lang="EN-GB" xml:lang="EN-GB"><span style="mso-element:field-begin"/><span style="mso-spacerun:yes"> </span>TOC
          \o "1-3" \h \z \t "Heading
          1;1;ANNEX;1;Biblio Title;1;Foreword Title;1;Intro Title;1" <span style="mso-element:field-separator"/></span>
            <span class="MsoHyperlink">
              <span lang="EN-GB" style="mso-no-proof:yes" xml:lang="EN-GB">
                <a href="#_Toc">1

                        Clause 4<span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-tab-count:1 dotted">. </span></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-begin"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"> PAGEREF _Toc \h </span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-separator"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB">1</span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"/><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-end"/></span></a>
              </span>
            </span>
          </p>
          <p class="MsoToc2">
            <span class="MsoHyperlink">
              <span lang="EN-GB" style="mso-no-proof:yes" xml:lang="EN-GB">
                <a href="#_Toc">1.1

                          Introduction

                          to this

                        <span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-tab-count:1 dotted">. </span></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-begin"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"> PAGEREF _Toc \h </span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-separator"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB">1</span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"/><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-end"/></span></a>
              </span>
            </span>
          </p>
          <p class="MsoToc2">
            <span class="MsoHyperlink">
              <span lang="EN-GB" style="mso-no-proof:yes" xml:lang="EN-GB">
                <a href="#_Toc">1.2

                          Clause 4.2<span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-tab-count:1 dotted">. </span></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-begin"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"> PAGEREF _Toc \h </span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-separator"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB">1</span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"/><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-end"/></span></a>
              </span>
            </span>
          </p>
          <p class="MsoToc1">
            <span class="MsoHyperlink">
              <span lang="EN-GB" style="mso-no-proof:yes" xml:lang="EN-GB">
                <a href="#_Toc">Annex A Annex First<span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-tab-count:1 dotted">. </span></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-begin"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"> PAGEREF _Toc \h </span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-separator"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB">1</span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"/><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-end"/></span></a>
              </span>
            </span>
          </p>
          <p class="MsoToc1">
            <span lang="EN-GB" xml:lang="EN-GB">
              <span style="mso-element:field-end"/>
            </span>
            <span lang="EN-GB" xml:lang="EN-GB">
              <o:p class="MsoNormal"> </o:p>
            </span>
          </p>
          <p class="MsoNormal"> </p>
        </div>
      OUTPUT

    FileUtils.rm_rf "test.doc"
    IsoDoc::WordConvert.new(WORD_HTML_CSS_WORDINTRO.dup)
      .convert("test", <<~INPUT, false)
        <iso-standard xmlns="http://riboseinc.com/isoxml">
          <sections>
            <clause id="A" inline-header="false" obligation="normative" displayorder="1">
              <fmt-title id="_">Clause 4</fmt-title>
              <clause id="N" inline-header="false" obligation="normative">
                <fmt-title id="_">Introduction
                  <bookmark id="Q"/>
                  to this
                  <fn reference="1" id="F1">
                    <p id="_ff27c067-2785-4551-96cf-0a73530ff1e6">Formerly denoted as 15 % (m/m).</p><fmt-fn-label><semx source="F1">1</semx></fmt-fn-label></fn>
                </fmt-title>
              </clause>
              <clause id="O" inline-header="false" obligation="normative">
                <fmt-title id="_">Clause 4.2</fmt-title>
                <p>A
                  <fn reference="1" id="F2">
                    <p id="_ff27c067-2785-4551-96cf-0a73530ff1e6">Formerly denoted as 15 % (m/m).</p><fmt-fn-label><semx source="F2">1</semx></fmt-fn-label></fn>
                  </p>
                  <clause id="P" inline-header="false" obligation="normative">
                    <fmt-title id="_">Clause 4.2.1</fmt-title>
                  </clause>
                </clause>
              </clause>
            </sections>
          </iso-standard>
      INPUT
    word = File.read("test.doc")
      .sub(/^.*<div class="WordSection2">/m,
           '<div class="WordSection2">')
      .sub(%r{<p class="MsoNormal">\s*<br clear="all" class="section"/>\s*</p>\s*<div class="WordSection3">.*$}m, "")

    expect(word.gsub(/_Toc\d\d+/, "_Toc")
      .gsub("<o:p>&#xA0;</o:p>", ""))
      .to be_xml_equivalent_to <<~'OUTPUT'
        <div class="WordSection2">
         An empty word intro page.

         <p class="MsoToc1"><span lang="EN-GB" xml:lang="EN-GB"><span style="mso-element:field-begin"/><span style="mso-spacerun:yes"> </span>TOC \o "1-2" \h \z \u <span style="mso-element:field-separator"/></span><span class="MsoHyperlink"><span lang="EN-GB" style="mso-no-proof:yes" xml:lang="EN-GB"><a href="#_Toc">Clause 4<span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-tab-count:1 dotted">. </span></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-begin"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"> PAGEREF _Toc \h </span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-separator"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB">1</span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"/><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-end"/></span></a></span></span></p><p class="MsoToc2"><span class="MsoHyperlink"><span lang="EN-GB" style="mso-no-proof:yes" xml:lang="EN-GB"><a href="#_Toc">Introduction

                   to this

                 <span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-tab-count:1 dotted">. </span></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-begin"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"> PAGEREF _Toc \h </span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-separator"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB">1</span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"/><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-end"/></span></a></span></span></p><p class="MsoToc2"><span class="MsoHyperlink"><span lang="EN-GB" style="mso-no-proof:yes" xml:lang="EN-GB"><a href="#_Toc">Clause 4.2<span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-tab-count:1 dotted">. </span></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-begin"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"> PAGEREF _Toc \h </span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-separator"/></span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB">1</span><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"/><span lang="EN-GB" class="MsoTocTextSpan" xml:lang="EN-GB"><span style="mso-element:field-end"/></span></a></span></span></p><p class="MsoToc1"><span lang="EN-GB" xml:lang="EN-GB"><span style="mso-element:field-end"/></span><span lang="EN-GB" xml:lang="EN-GB"><o:p class="MsoNormal"> </o:p></span></p><p class="MsoNormal"> </p></div>
      OUTPUT
  end

  it "inserts default paragraph between two tables for Word" do
    FileUtils.rm_rf "test.doc"
    IsoDoc::Iso::WordConvert
      .new(WORD_HTML_CSS.dup)
      .convert("test", <<~INPUT, false)
        <iso-standard xmlns="http://riboseinc.com/isoxml">
          <annex id="P" inline-header="false" obligation="normative" displayorder="1">
            <example id="_63112cbc-cde0-435f-9553-e0b8c4f5851c">
              <p id="_158d4efa-b1c9-4aec-b325-756de8e4c968">'1M', '01M', and '0001M' all describe the calendar month January.</p>
            </example>
            <example id="_63112cbc-cde0-435f-9553-e0b8c4f5851d">
              <p id="_158d4efa-b1c9-4aec-b325-756de8e4c969">'2M', '02M', and '0002M' all describe the calendar month February.</p>
            </example>
          </annex>
        </iso-standard>
      INPUT
    word = File.read("test.doc", encoding: "UTF-8")
      .sub(/^.*<div class="WordSection3">/m, '<div class="WordSection3">')
      .sub(%r{<br[^>]*>\s*<div class="colophon".*$}m, "")
    expect(word).to be_xml_equivalent_to <<~OUTPUT
      <div class="WordSection3">
        <p class="MsoNormal">
          <br clear="all" style="mso-special-character:line-break;page-break-before:always"/>
        </p>
        <div class="Section3">
          <a id="P" name="P"/>
          <div class="Example">
            <a id="_63112cbc-cde0-435f-9553-e0b8c4f5851c" name="_63112cbc-cde0-435f-9553-e0b8c4f5851c"/>
            <p class="Example">
              <span style="mso-tab-count:1">  </span>'1M', '01M', and '0001M' all describe the calendar month January.</p>
          </div>
          <div class="Example">
            <a id="_63112cbc-cde0-435f-9553-e0b8c4f5851d" name="_63112cbc-cde0-435f-9553-e0b8c4f5851d"/>
            <p class="Example">
              <span style="mso-tab-count:1">  </span>'2M', '02M', and '0002M' all describe the calendar month February.</p>
          </div>
        </div>
      </div>
    OUTPUT
  end

  it "processes editorial notes (Word)" do
    FileUtils.rm_rf "test.doc"
    IsoDoc::Iso::WordConvert
      .new(WORD_HTML_CSS.dup)
      .convert("test", <<~INPUT, false)
          <iso-standard xmlns="http://riboseinc.com/isoxml">
            <annex id="P" inline-header="false" obligation="normative" displayorder="1">
            <admonition id="_70234f78-64e5-4dfc-8b6f-f3f037348b6a" type="editorial">
                           <p id='_e94663cc-2473-4ccc-9a72-983a74d989f2'>
                   Only use paddy or parboiled rice for the
                   determination of husked rice yield.
                 </p>
          <p id="_e94663cc-2473-4ccc-9a72-983a74d989f3">Para 2.</p>
        </admonition>
            </annex>
          </iso-standard>
      INPUT
    word = File.read("test.doc", encoding: "UTF-8")
      .sub(/^.*<div class="WordSection3">/m, '<div class="WordSection3">')
      .sub(%r{<br[^>]*>\s*<div class="colophon".*$}m, "")
    output = <<~OUTPUT
      <div class='WordSection3'>
         <p class='MsoNormal'>
           <br clear='all' style='mso-special-character:line-break;page-break-before:always'/>
         </p>
         <div class='Section3'>
           <a name='P' id='P'/>
           <div class='zzHelp'>
             <a name='_' id='_'/>
             <p class='zzHelp'> Only use paddy or parboiled rice for the determination of husked rice yield. </p>
             <p class='zzHelp'>
               <a name='_' id='_'/>
               Para 2.
             </p>
           </div>
         </div>
       </div>
    OUTPUT
    expect(strip_guid(word)).to be_xml_equivalent_to output
  end

  it "processes boilerplate" do
    input = <<~INPUT
      <iso-standard xmlns="http://riboseinc.com/isoxml">
        <bibdata type="standard">
          <status>
            <stage>30</stage>
          </status>
        </bibdata>
        <metanorma-extension>
        <semantic-metadata>
        <stage-published>false</stage-published>
        </semantic-metadata>
        </metanorma-extension>
        <boilerplate>
          <copyright-statement>
            <clause id="boilerplate-copyright-default">
              <p id="boilerplate-year">© ISO 2019, Published in Switzerland</p>
              <p id="boilerplate-message">I am the Walrus.</p>
              <p id="boilerplate-name">ISO copyright office</p>
              <p align="left" id="boilerplate-address">ISO copyright office
                <br/>
                Ch. de Blandonnet 8 ?~@? CP 401
                <br/>
                CH-1214 Vernier, Geneva, Switzerland
                <br/>
                Phone: +41 22 749 01 11
                <br/>
                Email: copyright@iso.org
                <br/>
                www.iso.org</p>
            </clause>
            <clause id="added">
            <p>Is there anybody out there?</p>
            </clause>
          </copyright-statement>
          <license-statement>
            <clause>
              <title>Warning for Stuff</title>
              <p>This document is not an ISO International Standard. It is distributed for review and
      comment. It is subject to change without notice and may not be referred to as
      an International Standard.</p>
              <p>Recipients
      of this draft are invited to submit, with their comments, notification of any
      relevant patent rights of which they are aware and to provide supporting
      documentation.</p>
            </clause>
          </license-statement>
        </boilerplate>
      </iso-standard>
    INPUT

    presxml = <<~OUTPUT
      <iso-standard type="presentation" xmlns="http://riboseinc.com/isoxml">
        <bibdata type="standard">
          <status>
            <stage language="">30</stage>
            <stage language='en'>Committee draft</stage>
          </status>
        </bibdata>
        <metanorma-extension>
        <semantic-metadata>
        <stage-published>false</stage-published>
        </semantic-metadata>
        </metanorma-extension>
        <boilerplate>
          <copyright-statement>
            <clause inline-header="true" id="boilerplate-copyright-default">
              <p id="boilerplate-year">© ISO 2019, Published in Switzerland
               </p>
              <p id="boilerplate-message">I am the Walrus.
               </p>
              <p id="boilerplate-name">ISO copyright office</p>
              <p align="left" id="boilerplate-address">ISO copyright office
                <br/>
                Ch. de Blandonnet 8 ?~@? CP 401
                <br/>
                CH-1214 Vernier, Geneva, Switzerland
                <br/>
                Phone: +41 22 749 01 11
                <br/>
                Email: copyright@iso.org
                <br/>
                www.iso.org</p>
            </clause>
           <clause id="added" inline-header="true">
            <p>Is there anybody out there?</p>
         </clause>
          </copyright-statement>
          <license-statement>
            <clause id="_">
              <title id="_">Warning for Stuff</title>
           <fmt-title id="_" depth="1">
                 <semx element="title" source="_">Warning for Stuff</semx>
           </fmt-title>
              <p>This document is not an ISO International Standard. It is distributed for review and
             comment. It is subject to change without notice and may not be referred to as
             an International Standard.</p>
              <p>Recipients
             of this draft are invited to submit, with their comments, notification of any
             relevant patent rights of which they are aware and to provide supporting
             documentation.</p>
            </clause>
          </license-statement>
        </boilerplate>
      </iso-standard>
    OUTPUT

    pres_output = IsoDoc::Iso::PresentationXMLConvert
      .new(WORD_HTML_CSS.dup
      .merge(presxml_options))
      .convert("test", input, true)

    expect(strip_guid(pres_output)
      .sub(%r{<localized-strings>.*</localized-strings>}m, ""))
      .to be_xml_equivalent_to presxml

    FileUtils.rm_rf "test.html"

    FileUtils.rm_rf "test.doc"
    IsoDoc::Iso::WordConvert.new(WORD_HTML_CSS.dup)
      .convert("test", pres_output, false)
  end
end
