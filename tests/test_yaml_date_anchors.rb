#!/usr/bin/env ruby
# frozen_string_literal: true

require 'date'
require 'yaml'
require_relative '../lib/yaml_date_anchors'

PASS = 0
FAIL = 0

def assert(name, cond)
  if cond
    puts "  ✓ #{name}"
    true
  else
    puts "  ✗ #{name}"
    false
  end
end

failures = 0

puts '=== conference_dates breaks object identity ==='
start = Date.parse('2026-09-02')
finish = Date.parse('2026-09-04')
dates = YamlDateAnchors.conference_dates(start, finish)
failures += 1 unless assert('three days', dates.size == 3)
failures += 1 unless assert('first is start value', dates[0] == start)
failures += 1 unless assert('first is not same object', !dates[0].equal?(start))

ha = { 'start' => start, 'end' => finish, 'conference' => { 'dates' => dates } }
yaml = ha.to_yaml(ExplicitTypes: true)
failures += 1 unless assert('no &N anchor in dump', !yaml.match?(/&\d+/))
failures += 1 unless assert('no *N alias in dump', !yaml.match?(/\*\d+/))

puts '=== expand_text on Psych-style _config fragment ==='
sample = <<~YAML
  volume: '350'
  start: &1 2026-09-02
  end: 2026-09-04
  conference:
    dates:
    - *1
    - 2026-09-03
    - 2026-09-04
YAML
failures += 1 unless assert('needs_expand?', YamlDateAnchors.needs_expand?(sample))
fixed = YamlDateAnchors.expand_text(sample)
failures += 1 unless assert('anchor removed', !fixed.include?('&1'))
failures += 1 unless assert('alias expanded', fixed.include?('- 2026-09-02'))
failures += 1 unless assert('no leftover *1', !fixed.include?('*1'))
failures += 1 unless assert('start line plain', fixed.match?(/^start: 2026-09-02$/))

puts '=== expand_text on real fixture snippets ==='
%w[v329 v330 v348 v320].each do |v|
  path = "/tmp/#{v}_config.yml"
  next unless File.file?(path)
  raw = File.read(path)
  next unless YamlDateAnchors.needs_expand?(raw)
  fixed = YamlDateAnchors.expand_text(raw)
  failures += 1 unless assert("#{v} expanded clean", !YamlDateAnchors.needs_expand?(fixed))
  # Round-trip load must agree on start and first conference date
  orig = YAML.safe_load(raw, permitted_classes: [Date, Time], aliases: true)
  neu = YAML.safe_load(fixed, permitted_classes: [Date, Time], aliases: true)
  failures += 1 unless assert("#{v} start preserved", orig['start'] == neu['start'])
  failures += 1 unless assert(
    "#{v} dates[0] preserved",
    orig.dig('conference', 'dates', 0) == neu.dig('conference', 'dates', 0)
  )
end

puts
if failures.zero?
  puts 'All yaml_date_anchors tests passed.'
  exit 0
else
  puts "#{failures} failure(s)."
  exit 1
end
