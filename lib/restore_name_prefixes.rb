#!/usr/bin/env ruby
# frozen_string_literal: true

# =============================================================================
# restore_name_prefixes.rb — put back von-particles dropped from author[]
# =============================================================================
#
# Older posts were generated without author[].prefix, so "van der Schaar,
# Mihaela" in bibtex_author was published as "Mihaela Schaar". For each
# author whose YAML has no prefix, whose given and family names match the
# BibTeX-parsed bibtex_author, and whose BibTeX von part is made only of known
# particles, this adds "prefix: <particles>" after the family line (the
# layout lib/mlresearch.rb writes; the theme renders it).
#
# Check mode (default) lists what would change and exits 1 if anything is
# pending. --fix writes, and only when a re-parse shows the added prefixes are
# the sole change. Non-particle von parts (e.g. a lower-case "richard
# baraniuk" in the bib) are reported for a corrections entry instead.
#
# Usage:
#   ruby lib/restore_name_prefixes.rb -d VOLUME_DIR [--fix] [FILES...]

require 'optparse'
require 'yaml'
require 'date'
require 'bibtex'

module RestoreNamePrefixes
  PARTICLES = %w[
    van von der den de del della degli dei di da das do dos du des la le lo
    ten ter te zu zur vom am an af av ibn bin ben bint al el st
  ].freeze
  FRONTMATTER_RE = /\A---\s*\n(.*?\n)---\s*(?:\n|\z)/m

  module_function

  def load_frontmatter(text)
    m = FRONTMATTER_RE.match(text)
    return nil unless m

    YAML.safe_load(m[1], permitted_classes: [Date, Time, Symbol], aliases: true)
  rescue Psych::Exception
    nil
  end

  def parse_names(bib)
    entry = BibTeX.parse("@misc{x, author = {#{bib}}}")['x']
    return nil if entry.nil? || entry.author.nil?

    entry.author.map { |n| { given: n.given.to_s, family: n.family.to_s, prefix: n.prefix.to_s } }
  rescue StandardError
    nil
  end

  def fold(str)
    str.to_s.unicode_normalize(:nfkd).downcase.gsub(/[^a-z0-9]/, '')
  end

  def particle_prefix?(prefix)
    tokens = prefix.split(/\s+/)
    !tokens.empty? && tokens.all? { |t| PARTICLES.include?(t.delete("'’").downcase) }
  end

  # Returns { additions: [[index, prefix]], other: [[index, prefix]] }.
  def plan(data)
    out = { additions: [], other: [] }
    authors = data['author']
    bib = data['bibtex_author']
    return out unless authors.is_a?(Array) && bib.is_a?(String)

    parsed = parse_names(bib)
    return out if parsed.nil? || parsed.length != authors.length

    authors.each_with_index do |a, i|
      next unless a.is_a?(Hash) && a['prefix'].to_s.empty?

      b = parsed[i]
      next if b[:prefix].empty?
      next unless fold(a['family']) == fold(b[:family]) && fold(a['given']) == fold(b[:given])

      prefix = b[:prefix].gsub(/[{}]/, '')
      (particle_prefix?(prefix) ? out[:additions] : out[:other]) << [i, prefix]
    end
    out
  end

  # Insert "  prefix: P" after the family line of the i-th author item.
  def apply(text, additions)
    lines = text.lines
    author_start = lines.index { |l| l.start_with?('author:') }
    return nil unless author_start

    items = []
    (author_start + 1...lines.length).each do |j|
      l = lines[j]
      break unless l.start_with?('- ', '  ')

      items << j if l.start_with?('- ')
    end

    additions.sort_by { |i, _| -i }.each do |i, prefix|
      start = items[i]
      return nil unless start

      stop = items[i + 1] || (start + 1...lines.length).find { |j| !lines[j].start_with?('  ') } || lines.length
      fam = (start...stop).find { |j| lines[j] =~ /\A(?:- |  )family:/ }
      return nil unless fam

      lines.insert(fam + 1, "  prefix: #{YAML.dump(prefix).sub(/\A--- /, '').strip}\n")
    end
    lines.join
  end

  def expected(data, additions)
    copy = Marshal.load(Marshal.dump(data))
    additions.each { |i, prefix| copy['author'][i]['prefix'] = prefix }
    copy
  end
end

if $PROGRAM_NAME == __FILE__
  options = { directory: nil, fix: false }
  parser = OptionParser.new do |opts|
    opts.banner = 'Usage: restore_name_prefixes.rb -d VOLUME_DIR [--fix] [FILES...]'
    opts.on('-d', '--directory DIR', 'Volume directory (contains _posts/)') { |d| options[:directory] = d }
    opts.on('--fix', 'Write the prefixes') { options[:fix] = true }
  end
  parser.parse!

  unless options[:directory] && Dir.exist?(File.join(options[:directory], '_posts'))
    warn 'ERROR: -d VOLUME_DIR with a _posts/ directory is required'
    exit 2
  end

  files = ARGV.empty? ? Dir.glob(File.join(options[:directory], '_posts', '*.md')).sort : ARGV
  pending = 0
  refused = 0
  files.each do |path|
    text = File.read(path, encoding: 'UTF-8')
    data = RestoreNamePrefixes.load_frontmatter(text)
    next unless data.is_a?(Hash)

    plan = RestoreNamePrefixes.plan(data)
    rel = File.basename(path)
    plan[:other].each do |i, prefix|
      puts "  ? #{rel}: author ##{i} BibTeX von part #{prefix.inspect} is not a particle; needs a correction"
    end
    next if plan[:additions].empty?

    plan[:additions].each do |i, prefix|
      a = data['author'][i]
      puts "  + #{rel}: author ##{i} #{a['given']} #{a['family']} gets prefix #{prefix.inspect}"
    end
    pending += plan[:additions].length
    next unless options[:fix]

    fixed = RestoreNamePrefixes.apply(text, plan[:additions])
    if fixed.nil? || RestoreNamePrefixes.load_frontmatter(fixed) != RestoreNamePrefixes.expected(data, plan[:additions])
      refused += 1
      warn "  ✗ #{rel}: re-parse did not match the planned prefixes; not written"
      next
    end
    File.write(path, fixed)
  end

  verb = options[:fix] ? 'wrote' : 'pending'
  puts "restore_name_prefixes: #{pending} prefix(es) #{verb}"
  exit 2 if refused.positive?
  exit(options[:fix] || pending.zero? ? 0 : 1)
end
