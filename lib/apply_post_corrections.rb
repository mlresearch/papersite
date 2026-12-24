#!/usr/bin/env ruby
# frozen_string_literal: true

# =============================================================================
# apply_post_corrections.rb — apply hand-verified text corrections to _posts
# =============================================================================
#
# Some published-post defects need a person's judgement (a typed dash, an
# author's typo, a mis-split name) and cannot be repaired by pmlint posts --fix.
# Those decisions are recorded in a corrections YAML file, one entry each:
#
#   - volume: v29
#     post: 2013-10-21-Shen13.md
#     old: "14 real- word large-scale"
#     new: "14 real-world large-scale"
#     reason: "Typo in the submitted PDF; the paper says real-world elsewhere"
#
# old is matched against the raw post file and must occur exactly once.
# An entry whose old text is absent but whose new text is present counts as
# already applied, so re-runs are safe. Run this before pmlint posts --fix, so
# the wrap-hyphen repair does not act on text a correction replaces.
#
# Usage (read-only by default):
#   ruby lib/apply_post_corrections.rb -c FILE -d VOLUME_DIR [--volume vNNN]
#   ruby lib/apply_post_corrections.rb -c FILE -d VOLUME_DIR --fix
#
# --volume defaults to the basename of VOLUME_DIR.
# Exit: 0 nothing pending (or all written with --fix); 1 corrections pending
# (check mode); 2 an entry does not match, or a corrected post's front matter
# would not parse (nothing is written).

require 'date'
require 'optparse'
require 'yaml'

options = { fix: false }
OptionParser.new do |o|
  o.banner = 'Usage: apply_post_corrections.rb -c FILE -d VOLUME_DIR [--volume vNNN] [--fix]'
  o.on('-c', '--corrections FILE', 'Corrections YAML') { |f| options[:file] = f }
  o.on('-d', '--dir DIR', 'Volume checkout containing _posts/') { |d| options[:dir] = d }
  o.on('--volume VOL', 'Volume id to select entries (default: basename of DIR)') { |v| options[:volume] = v }
  o.on('--fix', 'Write the corrections') { options[:fix] = true }
end.parse!
abort 'apply_post_corrections: -c FILE and -d VOLUME_DIR are required' unless options[:file] && options[:dir]

volume = options[:volume] || File.basename(File.expand_path(options[:dir]))
entries = (YAML.safe_load(File.read(options[:file], encoding: 'UTF-8')) || []).select do |e|
  e.is_a?(Hash) && e['volume'].to_s == volume
end

if entries.empty?
  puts "apply_post_corrections: no corrections for #{volume}"
  exit 0
end

errors = []
pending = Hash.new { |h, k| h[k] = [] }
contents = {}

entries.each do |e|
  %w[post old new reason].each do |k|
    errors << "#{volume}: entry missing #{k}: #{e.inspect}" if e[k].to_s.empty?
  end
  next if %w[post old new].any? { |k| e[k].to_s.empty? }

  path = File.join(options[:dir], '_posts', e['post'])
  unless File.file?(path)
    errors << "#{volume}/#{e['post']}: post not found"
    next
  end
  raw = contents[path] ||= File.read(path, encoding: 'UTF-8')
  n = raw.scan(e['old']).length
  if n.zero? && raw.include?(e['new'])
    puts "  = #{e['post']}: already applied (#{e['reason']})"
  elsif n == 1
    pending[path] << e
    puts "  + #{e['post']}: #{e['old'].inspect} -> #{e['new'].inspect} (#{e['reason']})"
  else
    errors << "#{volume}/#{e['post']}: old text occurs #{n} times: #{e['old'].inspect}"
  end
end

unless errors.empty?
  errors.each { |m| warn "  ✗ #{m}" }
  warn "apply_post_corrections: #{errors.length} entry(ies) do not match; nothing written"
  exit 2
end

n_pending = pending.values.sum(&:length)
if n_pending.zero?
  puts "apply_post_corrections: nothing pending for #{volume}"
  exit 0
end

unless options[:fix]
  puts "apply_post_corrections: #{n_pending} correction(s) pending for #{volume} (re-run with --fix)"
  exit 1
end

fixed = pending.to_h do |path, list|
  text = contents[path]
  list.each { |e| text = text.sub(e['old']) { e['new'] } }
  [path, text]
end
unparsable = fixed.reject do |_path, text|
  fm = text[/\A---\s*\n(.*?\n)---\s*(?:\n|\z)/m, 1]
  fm && YAML.safe_load(fm, permitted_classes: [Date, Time, Symbol])
rescue Psych::Exception
  false
end
unless unparsable.empty?
  unparsable.each_key { |p| warn "  ✗ #{volume}/#{File.basename(p)}: front matter does not parse after the corrections" }
  warn 'apply_post_corrections: nothing written'
  exit 2
end
fixed.each { |path, text| File.write(path, text, encoding: 'UTF-8') }
puts "apply_post_corrections: wrote #{n_pending} correction(s) for #{volume}"
exit 0
