# frozen_string_literal: true

# Per-type missing before -> after / expected, per document and in total, from
# the summary.json of two run.rb output directories.
#
#   ruby scripts/docx-qa/table.rb BEFORE_DIR AFTER_DIR
require "json"

before, after = ARGV.map { |d| JSON.parse(File.read(File.join(d, "summary.json"))) }
types = %w[headings paragraphs tables table_rows table_cells figures images footnotes formulas math]
# A type's missing is the number of ids the checker names, or its shortfall
# when that is larger.
missing = ->(v) { [v[0], v[2].size].max }
total = Hash.new { |h, k| h[k] = [0, 0, 0] }
before.each do |doc, b|
  a = after[doc]
  next warn("#{doc}: not measured on both sides") unless b.is_a?(Hash) && a.is_a?(Hash)

  line = types.filter_map do |t|
    mb = missing.(b[t])
    ma = missing.(a[t])
    total[t][0] += mb
    total[t][1] += ma
    total[t][2] += b[t][1]
    "#{t}:#{mb}->#{ma}/#{b[t][1]}" if mb.positive? || ma.positive?
  end
  puts "#{doc}: #{line.join(' ')}"
end
puts "TOTAL (missing before -> after / expected)"
types.each { |t| puts "#{t}: #{total[t][0]} -> #{total[t][1]} / #{total[t][2]}" }
