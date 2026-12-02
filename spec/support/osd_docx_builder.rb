# frozen_string_literal: true

require "zip"

module OsdDocxBuilder
  W = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"

  def self.write(path, body:, properties: {})
    parts = {
      "word/document.xml" => %(<w:document xmlns:w="#{W}"><w:body>#{body}</w:body></w:document>),
      "docProps/core.xml" => core_properties,
      "[Content_Types].xml" => content_types(properties),
      "_rels/.rels" => relationships(properties),
    }
    parts["docProps/custom.xml"] = custom_properties(properties) unless properties.empty?
    Zip::File.open(path, create: true) do |zip|
      parts.each { |name, xml| zip.get_output_stream(name) { |io| io.write(xml) } }
    end
  end

  def self.paragraph(style, content)
    %(<w:p><w:pPr><w:pStyle w:val="#{style}"/></w:pPr>#{content}</w:p>)
  end

  def self.text(value)
    %(<w:r><w:t xml:space="preserve">#{value}</w:t></w:r>)
  end

  def self.field(instruction, cached)
    <<~XML
      <w:r><w:fldChar w:fldCharType="begin"/></w:r>
      <w:r><w:instrText>#{instruction}</w:instrText></w:r>
      <w:r><w:fldChar w:fldCharType="separate"/></w:r>
      #{text(cached)}
      <w:r><w:fldChar w:fldCharType="end"/></w:r>
    XML
  end

  def self.core_properties
    <<~XML
      <cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties"
                          xmlns:dc="http://purl.org/dc/elements/1.1/"
                          xmlns:dcterms="http://purl.org/dc/terms/"
                          xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
        <dc:title>Synthetic core title</dc:title>
        <dcterms:created xsi:type="dcterms:W3CDTF">2025-02-01T09:00:00Z</dcterms:created>
        <dcterms:modified xsi:type="dcterms:W3CDTF">2025-03-11T09:00:00Z</dcterms:modified>
      </cp:coreProperties>
    XML
  end

  def self.content_types(properties)
    custom = unless properties.empty?
               '<Override PartName="/docProps/custom.xml" ContentType="application/vnd.openxmlformats-officedocument.custom-properties+xml"/>'
             end
    <<~XML
      <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
        <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
        <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
        <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
        #{custom}
      </Types>
    XML
  end

  def self.relationships(properties)
    custom = unless properties.empty?
               '<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/custom-properties" Target="docProps/custom.xml"/>'
             end
    <<~XML
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
        <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
        #{custom}
      </Relationships>
    XML
  end

  def self.custom_properties(properties)
    entries = properties.each_with_index.map do |(name, value), index|
      <<~XML
        <property fmtid="{D5CDD505-2E9C-101B-9397-08002B2CF9AE}" pid="#{index + 2}" name="#{name}">
          <vt:lpwstr>#{value}</vt:lpwstr>
        </property>
      XML
    end
    <<~XML
      <Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/custom-properties"
                  xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">
        #{entries.join}
      </Properties>
    XML
  end
end
