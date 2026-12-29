#!/usr/bin/env ruby
# Write a small PDF for tests: make_pdf.rb OUTPUT PAGES LINE...
# Every page has the given lines at the top.

output, pages, *lines = ARGV
pages = Integer(pages)

text = lines.each_with_index.map do |line, i|
  "BT /F1 9 Tf 72 #{760 - 14 * i} Td (#{line.gsub(/[()\\]/) { |c| "\\#{c}" }}) Tj ET"
end.join("\n")

kids = Array.new(pages) { |i| "#{5 + i} 0 R" }.join(' ')
objects = [
  '<< /Type /Catalog /Pages 2 0 R >>',
  "<< /Type /Pages /Kids [#{kids}] /Count #{pages} >>",
  '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  "<< /Length #{text.bytesize} >>\nstream\n#{text}\nendstream"
]
pages.times do
  objects << '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] ' \
             '/Resources << /Font << /F1 3 0 R >> >> /Contents 4 0 R >>'
end

pdf = +"%PDF-1.4\n"
offsets = objects.each_with_index.map do |body, i|
  offset = pdf.bytesize
  pdf << "#{i + 1} 0 obj\n#{body}\nendobj\n"
  offset
end
xref = pdf.bytesize
pdf << "xref\n0 #{objects.size + 1}\n0000000000 65535 f \n"
offsets.each { |offset| pdf << format("%010d 00000 n \n", offset) }
pdf << "trailer\n<< /Size #{objects.size + 1} /Root 1 0 R >>\nstartxref\n#{xref}\n%%EOF\n"
File.binwrite(output, pdf)
