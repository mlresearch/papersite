#!/usr/bin/env ruby
# frozen_string_literal: true

# =============================================================================
# fill_bibtex_author.rb — add bibtex_author to published posts that lack it
# =============================================================================
#
# Older _posts carry only author[] (Unicode given/family). This builds the
# BibTeX author string "Family, Given and ..." from that list, encoding
# non-ASCII letters as braced LaTeX via unicode_replacements.yml
# (ç -> {\c{c}}, ł -> {\l}), and inserts it as one line directly before
# "author:" so the rest of the frontmatter is untouched.
#
# Usage (read-only by default):
#   ruby lib/fill_bibtex_author.rb -d VOLUME_DIR          # list posts lacking it
#   ruby lib/fill_bibtex_author.rb -d VOLUME_DIR --fix    # write them
#
# Exit: 0 nothing to add (or all written with --fix); 1 posts lack the field
# (check mode); 2 a name cannot be encoded (nothing is written).

require 'optparse'
require 'yaml'
require 'date'

UNICODE_REPLACEMENTS_FILE = File.expand_path('../unicode_replacements.yml', __dir__)
TEX_SPECIAL_RE = /[\\{}$%&#_~^]/

def load_letter_map
  map = YAML.load_file(UNICODE_REPLACEMENTS_FILE) || {}
  map.transform_values { |v| v.is_a?(Hash) ? v['replacement'] : v }
end

# Returns [encoded, nil] or [nil, error_message].
def encode_name_part(text, map)
  return ['', nil] if text.nil?

  s = text.to_s.unicode_normalize(:nfc)
  return [nil, "TeX special character in #{s.inspect}"] if s.match?(TEX_SPECIAL_RE)

  out = +''
  s.each_char do |c|
    if c.ascii_only?
      out << c
      next
    end
    rep = map[c]
    if rep.nil? || rep.include?('$')
      return [nil, format('no name-safe replacement for %s (U+%04X) in %s', c, c.ord, s.inspect)]
    end
    out << (rep.start_with?('{') || !rep.include?('\\') ? rep : "{#{rep}}")
  end
  [out, nil]
end

def bibtex_author_for(authors, map)
  parts = []
  authors.each do |a|
    return [nil, 'author entry is not a given/family mapping'] unless a.is_a?(Hash) && a['family']

    family, err = encode_name_part(a['family'], map)
    return [nil, err] if err

    given, err = encode_name_part(a['given'], map)
    return [nil, err] if err

    prefix, err = encode_name_part(a['prefix'], map)
    return [nil, err] if err

    suffix, err = encode_name_part(a['suffix'], map)
    return [nil, err] if err

    # BibTeX "von Last, Jr, First": van der Maaten, Laurens / Daum{\'e}, III, Hal
    last = prefix.empty? ? family : "#{prefix} #{family}"
    parts << if given.empty? then "#{last},,"
             elsif suffix.empty? then "#{last}, #{given}"
             else "#{last}, #{suffix}, #{given}"
             end
  end
  [parts.join(' and '), nil]
end

# Plain scalar when it round-trips through YAML; single-quoted otherwise.
def yaml_line(value)
  plain = "bibtex_author: #{value}"
  loaded = (YAML.safe_load(plain) rescue nil)
  return plain if loaded.is_a?(Hash) && loaded['bibtex_author'] == value

  "bibtex_author: '#{value.gsub("'", "''")}'"
end

options = { fix: false }
OptionParser.new do |o|
  o.banner = 'Usage: fill_bibtex_author.rb -d VOLUME_DIR [--fix]'
  o.on('-d', '--dir DIR', 'Volume checkout containing _posts/') { |d| options[:dir] = d }
  o.on('--fix', 'Write bibtex_author into posts that lack it') { options[:fix] = true }
end.parse!
abort 'fill_bibtex_author: -d VOLUME_DIR is required' unless options[:dir]

map = load_letter_map
planned = []
errors = []

Dir[File.join(options[:dir], '_posts', '*.md')].sort.each do |path|
  raw = File.read(path, encoding: 'UTF-8')
  fm = raw[/\A---\n(.*?)\n---/m, 1]
  next unless fm

  data = YAML.safe_load(fm, permitted_classes: [Date, Time, Symbol])
  next unless data.is_a?(Hash) && data['bibtex_author'].nil?
  next unless data['author'].is_a?(Array) && !data['author'].empty?

  rel = path.sub(%r{\A#{Regexp.escape(options[:dir])}/?}, '')
  if fm.scan(/^author:\s*$/).length != 1
    errors << "#{rel}: expected exactly one top-level 'author:' line"
    next
  end

  value, err = bibtex_author_for(data['author'], map)
  if err
    errors << "#{rel}: #{err}"
    next
  end
  planned << [path, rel, raw, yaml_line(value)]
end

unless errors.empty?
  errors.each { |e| warn "  ✗ #{e}" }
  warn "fill_bibtex_author: #{errors.length} post(s) cannot be encoded; nothing written"
  exit 2
end

if planned.empty?
  puts 'fill_bibtex_author: every post with authors already has bibtex_author'
  exit 0
end

planned.each do |path, rel, raw, line|
  puts "  #{rel}: #{line}"
  next unless options[:fix]

  File.write(path, raw.sub(/^author:\s*$/) { "#{line}\n#{$&}" }, encoding: 'UTF-8')
end

if options[:fix]
  puts "fill_bibtex_author: wrote bibtex_author to #{planned.length} post(s)"
  exit 0
end

puts "fill_bibtex_author: #{planned.length} post(s) lack bibtex_author (re-run with --fix)"
exit 1
