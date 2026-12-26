#!/usr/bin/env ruby
# frozen_string_literal: true

# =============================================================================
# unwrap_abstract_grouping_braces.rb — CIP-000F retrospective unwrap
# =============================================================================
#
# Published abstracts can still show leftover TeX grouping after accent decode,
# e.g. Kre{ĭ}n and Poincar{é}. This tool unwraps those braces outside math and
# composes a leftover dotless-i accent. It does not convert \emph / {\em} to
# HTML and does not reopen CIP-000E math-brace restoration.
#
# Modes:
#   1. Single volume (working tree on gh-pages; read-only by default):
#        ruby lib/unwrap_abstract_grouping_braces.rb -d VOLUME_DIR [--fix]
#
#   2. Read-only fleet survey across volume Git objects (never touches checkouts):
#        ruby lib/unwrap_abstract_grouping_braces.rb --fleet-survey ROOT [--json FILE]
#
# --fix rewrites only `abstract`, through AbstractParagraphRestorer.rewrite_post_abstract,
# and only when unwrap changes that field and leaves math spans byte-identical.

require 'optparse'
require 'json'
require_relative 'abstract_grouping_braces'
require_relative 'restore_abstract_paragraphs'

module UnwrapAbstractGroupingBraces
  R = AbstractParagraphRestorer
  G = AbstractGroupingBraces

  Hit = Struct.new(:post_id, :post_path, :snippet, :new_abstract, :note, keyword_init: true)

  module_function

  def snippet(text)
    s = text.to_s.gsub(/\s+/, ' ')
    m = s.match(/.{0,24}\{[^}]{0,12}\}.{0,24}/) || s.match(/.{0,24}ı[\u0300-\u036F]+.{0,24}/)
    (m ? m[0] : s[0, 60]).to_s
  end

  def analyze_abstract(abstract)
    current = abstract.to_s
    return nil if current.empty?

    composed, = TextFieldArtifacts.fix_dotless_i(current)
    grouped = G.unwrap_grouping(composed)
    return nil if grouped == current

    updated = grouped.unicode_normalize(:nfc)
    unless G.math_unchanged?(current, updated)
      return Hit.new(snippet: snippet(current), new_abstract: nil,
                     note: 'unwrap would change a math span')
    end

    Hit.new(snippet: snippet(current), new_abstract: updated, note: nil)
  end

  def posts_from_workdir(vol_dir)
    Dir.glob(File.join(vol_dir, '_posts', '*.{md,markdown}')).sort.filter_map do |full|
      fm = R.load_frontmatter(File.read(full, encoding: 'UTF-8'))
      next unless fm.is_a?(Hash)

      rel = full.sub(%r{\A#{Regexp.escape(vol_dir)}/?}, '')
      [rel, fm, full]
    end
  end

  def run_volume(vol_dir, fix: false)
    posts = posts_from_workdir(vol_dir)
    hits = []
    posts.each do |rel, fm, full|
      hit = analyze_abstract(fm['abstract'])
      next unless hit

      hit.post_id = fm['id']
      hit.post_path = rel
      hits << [hit, full]
    end

    puts "#{vol_dir}: posts=#{posts.size} leftover=#{hits.size}"
    written = 0
    errors = 0
    hits.each do |hit, full|
      label = "#{hit.post_path} (#{hit.post_id}): #{hit.snippet}"
      if hit.new_abstract.nil?
        warn "  BLOCKED #{label} — #{hit.note}"
        errors += 1
        next
      end
      unless fix
        puts "  would fix #{label}"
        next
      end
      updated, err = R.rewrite_post_abstract(File.read(full, encoding: 'UTF-8'), hit.new_abstract)
      if err
        warn "  ERROR #{hit.post_path}: #{err}"
        errors += 1
      else
        File.write(full, updated, encoding: 'UTF-8')
        written += 1
        puts "  fixed #{label}"
      end
    end
    puts "  wrote #{written} post(s)" if fix
    errors.zero? ? 0 : 1
  end

  def survey_volume(dir)
    ref, posts = R.git_gh_pages_posts(dir)
    return { status: 'no_gh_pages' } unless ref
    return { status: 'no_posts', ref: ref } if posts.empty?

    hits = posts.filter_map do |path, fm|
      hit = analyze_abstract(fm['abstract'])
      next unless hit

      {
        'id' => fm['id'],
        'path' => path,
        'snippet' => hit.snippet,
        'blocked' => hit.new_abstract.nil?,
        'note' => hit.note
      }
    end
    { status: 'ok', ref: ref, posts: posts.size, leftover: hits.size, hits: hits }
  end

  def run_fleet_survey(root_dir, json_file: nil)
    vol_dirs = Dir.glob(File.join(root_dir, '{v,r}[0-9]*'))
                  .select { |d| File.basename(d).match?(/\A[vr]\d+\z/) && File.exist?(File.join(d, '.git')) }
                  .sort_by { |d| [File.basename(d)[0], File.basename(d)[1..].to_i] }

    rows = vol_dirs.to_h do |dir|
      [File.basename(dir), survey_volume(dir)]
    rescue StandardError => e
      [File.basename(dir), { status: 'error', note: e.message }]
    end

    ok_rows = rows.select { |_, r| r[:status] == 'ok' }
    leftover_vols = ok_rows.select { |_, r| r[:leftover].to_i.positive? }
    leftover_posts = leftover_vols.values.sum { |r| r[:leftover].to_i }

    puts '=== CIP-000F Fleet Grouping-Brace Survey (read-only) ==='
    puts "Volumes scanned:     #{rows.size}"
    rows.values.group_by { |r| r[:status] }.sort.each { |s, rs| puts "  #{s.ljust(16)}#{rs.size}" }
    puts "Volumes with leftovers: #{leftover_vols.size}"
    puts "Posts with leftovers:   #{leftover_posts}"
    puts
    puts 'Per-volume leftover counts:'
    leftover_vols.each do |vol, r|
      puts format('  %-6s posts=%-4d leftover=%d', vol, r[:posts], r[:leftover])
      r[:hits].first(8).each do |h|
        flag = h['blocked'] ? ' BLOCKED' : ''
        puts "    #{h['id']}: #{h['snippet']}#{flag}"
      end
      extra = r[:hits].size - 8
      puts "    … #{extra} more" if extra.positive?
    end

    File.write(json_file, JSON.pretty_generate(rows)) if json_file
    0
  end
end

if $PROGRAM_NAME == __FILE__
  vol_dir = nil
  fleet_root = nil
  json_file = nil
  fix = false

  OptionParser.new do |opts|
    opts.banner = 'Usage: unwrap_abstract_grouping_braces.rb [-d VOL_DIR [--fix]] | ' \
                  '[--fleet-survey ROOT [--json FILE]]'
    opts.on('-d', '--dir DIR', 'Volume directory (on gh-pages)') { |v| vol_dir = v }
    opts.on('--fix', 'Write unwrapped abstracts in place') { fix = true }
    opts.on('--fleet-survey ROOT', 'Read-only survey across v*/r* repos under ROOT') { |v| fleet_root = v }
    opts.on('--json FILE', 'Write the fleet survey as JSON') { |v| json_file = v }
  end.parse!

  if fleet_root
    exit UnwrapAbstractGroupingBraces.run_fleet_survey(fleet_root, json_file: json_file)
  elsif vol_dir
    exit UnwrapAbstractGroupingBraces.run_volume(vol_dir, fix: fix)
  else
    warn 'Specify either -d VOL_DIR or --fleet-survey ROOT'
    exit 2
  end
end
