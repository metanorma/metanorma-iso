# frozen_string_literal: true

# Names, for every id a docx_content_check report lists as missing, the kind of
# element it is in the presentation XML, so that the lumped "paragraphs" row
# can be split by element type, and prints one line per id.
#
#   ruby scripts/docx-qa/classify.rb LIST OUT_DIR   (OUT_DIR from run.rb)
#
# Line: doc<TAB>type<TAB>row<TAB>id<TAB>element<TAB>parent<TAB>section
# The checker's ids are the id / original-id / semx-id / anchor attribute of
# the element, or its XPath when it has none; a term source is reported
# against its term. No document text is printed.
require "json"
require "nokogiri"

module DocxQa
  # The rows of the report: the checker's "paragraphs" type holds several
  # element kinds.
  ROWS = {
    "p" => "paragraphs", "li" => "list items", "dt" => "definition-list terms",
    "bibitem" => "bibliography entries", "sourcecode" => "code",
    "fmt-termsource" => "term sources", "term" => "term sources",
    "fmt-title" => "headings",
    "fmt-name" => "captions", "note" => "notes", "td" => "table cells",
    "th" => "table cells", "tr" => "table rows", "table" => "tables",
    "figure" => "figures", "image" => "figures", "fmt-stem" => "math",
    "formula" => "formulas", "fmt-fn-body" => "footnotes"
  }.freeze
  # Containers that make a <p> a list item, caption, note or table cell.
  CONTAINERS = %w[li note td th fmt-name example admonition quote].freeze
  CONTAINER_ROWS = { "li" => "list items", "note" => "notes",
                     "td" => "table cells", "th" => "table cells",
                     "fmt-name" => "captions", "example" => "examples",
                     "admonition" => "admonitions", "quote" => "quotes" }.freeze
  ATTRS = %w[id original-id semx-id anchor].freeze

  # Finds the element of +id+ (an attribute value or an XPath).
  def self.find(doc, id)
    return doc.at_xpath(id) if id.start_with?("/")

    ATTRS.each do |a|
      el = doc.at_xpath("//*[@#{a}=#{quote(id)}]")
      return el if el
    end
    nil
  end

  def self.quote(str)
    str.include?("'") ? %("#{str}") : "'#{str}'"
  end

  # The row an element belongs to: its own kind, or, for a <p>, the container
  # that makes it a list item, note, caption or table cell.
  def self.row_of(elem)
    return "unknown" unless elem

    if ["p", "semx"].include?(elem.name)
      box = elem.ancestors.find { |a| CONTAINERS.include?(a.name) }
      return CONTAINER_ROWS.fetch(box.name) if box
    end
    ROWS.fetch(elem.name, elem.name == "p" ? "paragraphs" : elem.name)
  end

  # The nearest section element, as "name/id".
  def self.section_of(elem)
    sec = elem&.ancestors&.find do |a|
      %w[clause annex foreword introduction references terms definitions
         abstract acknowledgements preface sections bibliography].include?(a.name)
    end
    if sec
      "#{sec.name}#{"/#{sec['id']}" if sec['id']}"
    else
      ""
    end
  end

  # Not rendered text: heading numbers (Word numbers headings itself), math
  # (counted on its own) and metadata.
  NOT_TEXT = %w[fmt-stem stem image svg fmt-xref-label fmt-fn-label
                fmt-annotation-start fmt-annotation-end].freeze
  NOT_TEXT_CLASSES = %w[fmt-caption-label fmt-caption-delim].freeze

  def self.norm(text)
    text.unicode_normalize(:nfkc).downcase.gsub(/[^\p{L}\p{N}]/, "")
  end

  # The text of +el+ as it is compared; +label+ false leaves out the number
  # and the delimiter of a heading or caption.
  def self.text_of(elem, label: true)
    elem.children.map do |c|
      if c.text? then c.text
      elsif skipped?(c, label) then ""
      else text_of(c, label: label)
      end
    end.join
  end

  def self.skipped?(node, label)
    !node.element? || NOT_TEXT.include?(node.name) ||
      (!label && NOT_TEXT_CLASSES.include?(node["class"]))
  end

  # Normalised text of every paragraph of the DOCX (body, tables, notes),
  # with the style of each: [[text, style], ...].
  def self.docx_paragraphs(path)
    require "zip"
    Zip::File.open(path) do |zip|
      zip.glob("word/{document,footnotes,endnotes,header*,footer*}.xml")
        .flat_map do |entry|
          d = Nokogiri::XML(entry.get_input_stream.read)
          d.remove_namespaces!
          d.xpath("//p").map do |p|
            [norm(p.xpath(".//t").map(&:text).join),
             p.at_xpath("pPr/pStyle")&.[]("val").to_s]
          end
        end
    end
  end

  # Where the DOCX has the element's text: "style=X" for the style of the
  # paragraph that holds it, "no" when no paragraph does. A heading is looked
  # up without its number (Word numbers headings from the style).
  HEADING_STYLE = /\A(Heading|a\d|ANNEX|Terms|zz)/

  # The paragraph with exactly +own+ as text. A heading's text ("General")
  # may also be a table cell, so a paragraph with a heading style comes first.
  def self.exact_match(paras, own, heading)
    same = paras.select { |t, _| t == own }
    return same.first unless heading

    same.find { |_, style| style.match?(HEADING_STYLE) } || same.first
  end

  def self.found_in(elem, paras)
    return "n/a" unless elem

    heading = elem.name == "fmt-title"
    own = norm(text_of(elem, label: !heading))
    return "empty" if own.empty?

    exact = exact_match(paras, own, heading)
    return "style=#{exact.last}" if exact

    # Only part of a longer paragraph (a number, a label or a run-in head
    # may come with it): not proof that the paragraph is there.
    part = paras.find { |t, _| t.include?(own) }
    part ? "partial,style=#{part.last}" : "no"
  end

  def self.classify(pres_path, report, docx_path = nil)
    doc = Nokogiri::XML(File.read(pres_path, encoding: "UTF-8"))
    doc.remove_namespaces!
    paras = docx_path && File.exist?(docx_path) ? docx_paragraphs(docx_path) : []
    report["types"].flat_map do |type, v|
      v["missing_ids"].map do |id|
        el = find(doc, id)
        [type, row_of(el), id, el&.name.to_s, el&.parent&.name.to_s,
         section_of(el), type == "math" ? "n/a" : found_in(el, paras)]
      end
    end
  end

  # Counts of rows per type: { ["paragraphs", "list items"] => n }.
  def self.tally(lines)
    lines.map { |l| l.first(2) }.tally
  end
end

if $PROGRAM_NAME == __FILE__
  list, out, dest = ARGV
  lines = File.readlines(list, chomp: true).reject(&:empty?).flat_map do |line|
    idx, xml = line.split("\t", 2)
    json = File.join(out, "#{idx}.json")
    next [] unless File.exist?(json)

    DocxQa.classify(xml, JSON.parse(File.read(json)),
                    File.join(out, "#{idx}.docx")).map do |l|
      [idx, *l].join("\t")
    end
  end
  text = "#{lines.join("\n")}\n"
  dest ? File.write(dest, text) : $stdout.write(text)
end
