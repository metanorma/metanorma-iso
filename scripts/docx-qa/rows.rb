# frozen_string_literal: true

# The report's rows, one per element kind: expected, missing before and
# missing after, in total and per document. The checker's "paragraphs" type
# holds list items, notes, definition-list terms, bibliography entries, code
# and term sources too; this splits it by the element each id names.
#
#   CHECK_SCRIPT=/path/to/docx_content_check.rb \
#     ruby scripts/docx-qa/rows.rb LIST BEFORE_DIR AFTER_DIR
#
# BEFORE_DIR and AFTER_DIR are run.rb output directories. Expected comes from
# the checker's own reading of the presentation XML (its blocks), so it agrees
# with the "expected" of the report.
require "json"
require_relative "classify"

module DocxQa
  TEXT_TYPES = %w[headings paragraphs figures].freeze

  # { row => expected } for one presentation XML, from the checker's blocks.
  def self.expected_rows(pres_path)
    doc = Nokogiri::XML(File.read(pres_path, encoding: "UTF-8"))
    doc.remove_namespaces!
    pres = DocxContentCheck::Presentation.new(File.read(pres_path, encoding: "UTF-8"))
    pres.blocks.select { |b| TEXT_TYPES.include?(b.type) }
      .map { |b| [b.type, row_of(find(doc, b.id))] }.tally
  end

  # { [type, row] => missing } of one report (ids only: the checker names an
  # id per missing block).
  def self.missing_rows(lines)
    lines.map { |l| [l[0], l[1]] }.tally
  end
end

if $PROGRAM_NAME == __FILE__
  list, before, after, dest = ARGV
  load ENV.fetch("CHECK_SCRIPT")
  expected = Hash.new(0)
  miss = { before: Hash.new(0), after: Hash.new(0) }
  per_doc = []
  File.readlines(list, chomp: true).reject(&:empty?).each do |line|
    idx, xml = line.split("\t", 2)
    DocxQa.expected_rows(xml).each { |k, n| expected[k] += n }
    { before: before, after: after }.each do |side, dir|
      json = File.join(dir, "#{idx}.json")
      next unless File.exist?(json)

      lines = DocxQa.classify(xml, JSON.parse(File.read(json)))
      DocxQa.missing_rows(lines).each do |k, n|
        miss[side][k] += n
        per_doc << [idx, side, *k, n]
      end
    end
  end
  out = ["row\texpected\tmissing before\tmissing after"]
  (expected.keys | miss[:before].keys | miss[:after].keys).sort.each do |k|
    out << [k.join(" / "), expected[k], miss[:before][k], miss[:after][k]].join("\t")
  end
  out << ""
  out << "doc\tside\ttype\trow\tmissing"
  per_doc.sort.each { |r| out << r.join("\t") }
  text = "#{out.join("\n")}\n"
  dest ? File.write(dest, text) : $stdout.write(text)
end
