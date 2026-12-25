#!/usr/bin/env ruby
# frozen_string_literal: true

# =============================================================================
# restore_abstract_braces.rb — CIP-000E retrospective brace restoration
# =============================================================================
#
# Until a8eb26d (2018-07-04) mlresearch.rb ran the full title `detex` on
# abstracts, including LaTeX::Decode::Base.strip_braces, so published math
# lost its grouping (`(2k)^{-1}` became `(2k)^-1`, `\mathbb{R}` became
# `\mathbbR`). This tool rebuilds those abstracts from the intake .bib with
# the current pipeline and converts text-mode markup to HTML.
#
# Modes:
#   1. Single volume (working tree on gh-pages; read-only by default):
#        ruby lib/restore_abstract_braces.rb -d VOLUME_DIR [--bib FILE]
#            [--macros FILE] [--accept ID,ID] [--fix]
#
#   2. Read-only fleet survey across volume Git objects (never touches checkouts):
#        ruby lib/restore_abstract_braces.rb --fleet-survey ROOT [--json FILE]
#
# Safety:
#   - A volume is eligible only if the 2017 model reproduces every
#     first-published abstract (the model validation gate); --fix refuses
#     otherwise.
#   - --fix writes unedited damage, hand edits on the edit path to the .bib
#     text, and posts that already match the .bib text but still carry
#     text-mode markup. Divergent posts are written only when named with
#     --accept.
#   - Posts with LaTeX commands left outside math after conversion are skipped.
#   - Writes go through AbstractParagraphRestorer.rewrite_post_abstract, which
#     refuses unless every other front matter key is unchanged.

require 'optparse'
require 'open3'
require 'json'
require_relative 'restore_abstract_paragraphs'

module AbstractBraceRestorer
  R = AbstractParagraphRestorer

  STRIP_BRACES_REMOVED = Date.new(2018, 7, 4)
  MATH_RE = /\$\$.*?\$\$|\$.*?\$|\\\(.*?\\\)|\\\[.*?\\\]/m
  RESTORE_CLASSES = %i[markup unedited on_path].freeze

  Entry = Struct.new(:key, :title, :firstpage, :raw_abstract, keyword_init: true)

  PostResult = Struct.new(
    :post_path, :post_id, :classification, :new_abstract, :note, keyword_init: true
  )

  module_function

  # The 2017 abstract conversion: line wraps folded to spaces (bibtex-ruby
  # `strip: true`), then the title detex chain including strip_braces.
  def legacy_2017(raw_abstract)
    s = raw_abstract.gsub(/\n\s*/, ' ').dup.force_encoding('UTF-8')
    LaTeX::Decode::Base.normalize(s)
    LaTeX::Decode::Accents.decode!(s)
    LaTeX::Decode::Diacritics.decode!(s)
    LaTeX::Decode::Punctuation.decode!(s)
    LaTeX::Decode::Symbols.decode!(s)
    LaTeX::Decode::Greek.decode!(s)
    LaTeX::Decode::Base.strip_braces(s)
    LaTeX.normalize_C(s)
  end

  def modern(raw_abstract)
    R.safe_detex_abstract(raw_abstract)
  end

  def norm(str)
    s = str.to_s.dup.force_encoding('UTF-8')
    s = s.scrub unless s.valid_encoding?
    s.tr("\u00A0", ' ').gsub(/\r ?/, ' ').gsub(/[[:space:]]+/, ' ').strip
  end

  # Hyyrö bit-parallel LCS length.
  def lcs_length(a, b)
    a, b = b, a if a.length < b.length
    return 0 if b.empty?

    masks = Hash.new(0)
    a.each_char.with_index { |ch, i| masks[ch] |= (1 << i) }
    full = (1 << a.length) - 1
    v = full
    b.each_char do |ch|
      u = v & masks[ch]
      v = ((v + u) | (v - u)) & full
    end
    a.length - v.to_s(2).count('1')
  end

  # Insert/delete edit distance.
  def edit_distance(a, b)
    a.length + b.length - 2 * lcs_length(a, b)
  end

  # True when +current+ lies on a shortest insert/delete path from +legacy+ to
  # +modern+, so replacing it with +modern+ loses no hand edit.
  def on_edit_path?(legacy, current, modern)
    edit_distance(legacy, current) + edit_distance(current, modern) == edit_distance(legacy, modern)
  end

  # Replace undefined author macros, e.g. { 'R' => '\mathbb{R}' }. A trailing
  # empty group (`\x{}`) is consumed with the macro.
  def apply_macros(abstract, macros)
    (macros || {}).reduce(abstract) do |s, (name, replacement)|
      s.gsub(/\\#{Regexp.escape(name)}(?:\{\})?(?![A-Za-z])/) { replacement }
    end
  end

  # Convert text-mode LaTeX to HTML outside math. Returns [html, leftover],
  # where leftover lists LaTeX commands still outside math.
  def text_markup_to_html(abstract)
    math = []
    s = abstract.gsub(MATH_RE) do |m|
      math << m
      "\u0000#{math.size - 1}\u0000"
    end
    s = s.gsub('\\/', '')
    s = s.gsub(/\{\\(?:em|it|sl)\s+([^{}]*)\}/) { "<em>#{Regexp.last_match(1)}</em>" }
    s = s.gsub(/\{\\bf\s+([^{}]*)\}/) { "<strong>#{Regexp.last_match(1)}</strong>" }
    s = s.gsub(/\\(?:emph|textit)\{([^{}]*)\}/) { "<em>#{Regexp.last_match(1)}</em>" }
    s = s.gsub(/\\textbf\{([^{}]*)\}/) { "<strong>#{Regexp.last_match(1)}</strong>" }
    s = s.gsub(/\\textsc\{([^{}]*)\}/) { "<span style=\"font-variant: small-caps;\">#{Regexp.last_match(1)}</span>" }
    s = s.gsub(/\\underline\{([^{}]*)\}/) { "<u>#{Regexp.last_match(1)}</u>" }
    s = s.gsub(/\s*\\begin\{(itemize|enumerate)\}(.*?)\\end\{\1\}\s*/m) do
      list_to_html(Regexp.last_match(1), Regexp.last_match(2))
    end
    leftover = s.scan(/\\[A-Za-z]+/).uniq
    s = s.gsub(/(?<!\\)[{}]/, '')
    s = s.gsub(/\u0000(\d+)\u0000/) { math[Regexp.last_match(1).to_i] }
    s = s.gsub(/[ \t]+/, ' ').gsub(/ +(\n)/, '\1').gsub(/(\n) +/, '\1').strip
    [s, leftover]
  end

  def list_to_html(env, body)
    tag = env == 'itemize' ? 'ul' : 'ol'
    items = body.split(/\\item\b\s*/).map(&:strip).reject(&:empty?)
    labelled = !items.empty? && items.all? { |i| i.start_with?('[') }
    lis = items.map do |item|
      if labelled
        label, text = item.match(/\A\[(.*?)\]\s*(.*)\z/m).captures
        "<li>#{label} #{text.gsub(/\s*\n\s*/, ' ')}</li>"
      else
        "<li>#{item.gsub(/\s*\n\s*/, ' ')}</li>"
      end
    end
    style = labelled ? ' style="list-style-type: none;"' : ''
    " <#{tag}#{style}>#{lis.join}</#{tag}> "
  end

  def title_key(title)
    R.safe_detex(title.to_s).downcase.gsub(/[^[:alnum:]]/, '')
  rescue StandardError
    title.to_s.downcase.gsub(/[^[:alnum:]]/, '')
  end

  def parse_entries(raw_bib)
    clean = raw_bib.dup.force_encoding('UTF-8')
    clean = clean.scrub unless clean.valid_encoding?
    clean = clean.gsub(/\r\n?/, "\n")

    strings = []
    blocks = []
    R.slice_bibtex_blocks(clean).each do |type, block|
      if type == 'string'
        strings << block
      elsif type == 'inproceedings'
        blocks << block
      end
    end
    prefix = strings.empty? ? '' : "#{strings.join("\n")}\n"

    blocks.filter_map do |block|
      bib = BibTeX.parse("#{prefix}#{block}", strip: false)
      entry = (bib['@inproceedings'] || []).first
      next unless entry

      entry.replace(bib.q('@string'))
      entry.join
      raw_abs = entry[:abstract]&.to_s
      next if raw_abs.nil? || raw_abs.strip.empty?

      Entry.new(
        key: entry.key.to_s,
        title: entry[:title].to_s,
        firstpage: entry[:pages].to_s[/\A\s*(\d+)/, 1],
        raw_abstract: raw_abs
      )
    rescue StandardError
      next
    end
  end

  # Match posts ([path, fm] pairs) to entries by first page, falling back to
  # title among entries sharing the page or across the volume. Post ids were
  # generated at publication and do not equal .bib keys.
  def match_posts(entries, posts)
    by_page = entries.group_by(&:firstpage)
    by_title = entries.group_by { |e| title_key(e.title) }
    posts.to_h do |path, fm|
      tkey = title_key(fm['title'])
      same_page = by_page[fm['firstpage'].to_s] || []
      entry =
        if same_page.size == 1
          same_page.first
        elsif (hit = same_page.select { |e| title_key(e.title) == tkey }).size == 1
          hit.first
        elsif (by_title[tkey] || []).size == 1
          by_title[tkey].first
        end
      [path, entry]
    end
  end

  def entry_post_index(entries, posts)
    matched = match_posts(entries, posts)
    posts.each_with_object({}) do |(path, fm), idx|
      entry = matched[path]
      idx[entry.key] = [path, fm] if entry
    end
  end

  # Classify the current post given its .bib entry and the abstract as first
  # published.
  def classify(entry, first_abstract, post_path, fm, macros: nil, accept: false)
    current = fm['abstract'].to_s
    legacy = legacy_2017(entry.raw_abstract)
    mod = modern(entry.raw_abstract)
    target, leftover = text_markup_to_html(apply_macros(mod, macros))
    base = { post_path: post_path, post_id: fm['id'] }

    if first_abstract && norm(first_abstract) != norm(legacy)
      return PostResult.new(**base, classification: :model_mismatch,
                                    note: 'first-published abstract differs from the 2017 model')
    end

    cur = norm(current)
    return PostResult.new(**base, classification: :unaffected) if cur == norm(target)

    cls =
      if cur == norm(mod) then :markup
      elsif cur == norm(legacy) then :unedited
      elsif on_edit_path?(norm(legacy), cur, norm(mod)) then :on_path
      else :divergent
      end

    note = nil
    if cls == :divergent
      note = "edit=#{edit_distance(norm(legacy), cur)} remaining=#{edit_distance(cur, norm(mod))}"
    end
    restore = RESTORE_CLASSES.include?(cls) || (cls == :divergent && accept)
    if restore && !leftover.empty?
      return PostResult.new(**base, classification: :blocked,
                                    note: "LaTeX outside math after conversion: #{leftover.join(' ')}")
    end

    PostResult.new(**base, classification: cls, new_abstract: restore ? target : nil, note: note)
  end

  def analyze(entries, current_posts, first_posts, macros: {}, accept: [])
    current_idx = entry_post_index(entries, current_posts)
    first_idx = entry_post_index(entries, first_posts)
    results = entries.filter_map do |entry|
      path, fm = current_idx[entry.key]
      next unless path

      first_fm = first_idx[entry.key]&.last
      classify(entry, first_fm && first_fm['abstract'].to_s, path, fm,
               macros: macros[fm['id'].to_s], accept: accept.include?(fm['id'].to_s))
    end
    matched = results.map(&:post_path)
    unmatched = current_posts.map(&:first).reject { |p| matched.include?(p) }
    [results, unmatched]
  end

  def gate_passes?(results)
    results.none? { |r| r.classification == :model_mismatch }
  end

  def git_ok?(repo_dir, *args)
    _, ok = Open3.capture2('git', '-C', repo_dir, *args)
    ok.success?
  end

  # Commit that first added _posts/ on +ref+, with its committer date.
  def first_posts_commit(repo_dir, ref)
    out, ok = Open3.capture2('git', '-C', repo_dir, 'log', '--reverse', '--diff-filter=A',
                             '--format=%H %cI', ref, '--', '_posts')
    return nil unless ok.success?

    line = out.lines.first
    return nil unless line

    sha, date = line.split
    [sha, Date.parse(date)]
  end

  # All _posts/*.md at +rev+ as [path, fm] pairs, read without a checkout.
  def posts_at(repo_dir, rev)
    ls_out, ok = Open3.capture2('git', '-C', repo_dir, 'ls-tree', '--name-only', rev, '_posts/')
    return [] unless ok.success?

    paths = ls_out.lines.map(&:strip).select { |p| p.end_with?('.md', '.markdown') }
    return [] if paths.empty?

    specs = paths.map { |p| "#{rev}:#{p}\n" }.join
    batch_out, ok = Open3.capture2('git', '-C', repo_dir, 'cat-file', '--batch',
                                   stdin_data: specs, binmode: true)
    return [] unless ok.success?

    posts = []
    pos = 0
    paths.each do |path|
      nl = batch_out.index("\n", pos)
      break unless nl

      parts = batch_out[pos...nl].split(' ')
      pos = nl + 1
      next if parts[1] == 'missing'

      size = parts[2].to_i
      content = batch_out.byteslice(pos, size).force_encoding('UTF-8')
      pos += size + 1
      fm = R.load_frontmatter(content)
      posts << [path, fm] if fm.is_a?(Hash)
    end
    posts
  end

  def entries_from_blobs(blobs)
    seen = {}
    blobs.flat_map { |_sha, _path, raw| parse_entries(raw) }.reject do |e|
      dup = seen[[e.firstpage, title_key(e.title)]]
      seen[[e.firstpage, title_key(e.title)]] = true
      dup
    end
  end

  def load_macros(file)
    return {} unless file

    data = YAML.safe_load(File.read(file)) || {}
    data.transform_keys(&:to_s).transform_values { |m| m.transform_keys(&:to_s) }
  end

  def counts(results)
    results.group_by(&:classification).transform_values(&:size)
  end

  def format_counts(c)
    %i[unaffected markup unedited on_path divergent blocked model_mismatch]
      .map { |k| "#{k}=#{c[k] || 0}" }.join(' ')
  end

  def run_volume(vol_dir, bib_file: nil, macros_file: nil, accept: [], fix: false)
    blobs = bib_file ? [['FILE', bib_file, File.binread(bib_file)]] : R.git_bib_blobs(vol_dir)
    if blobs.empty?
      puts "#{vol_dir}: no .bib found in Git history (or pass --bib)"
      return 0
    end
    entries = entries_from_blobs(blobs)

    first = first_posts_commit(vol_dir, 'HEAD')
    unless first
      warn "#{vol_dir}: no commit adding _posts/ found on HEAD"
      return 1
    end
    first_posts = posts_at(vol_dir, first[0])

    current_posts = Dir.glob(File.join(vol_dir, '_posts', '*.{md,markdown}')).sort.filter_map do |full|
      fm = R.load_frontmatter(File.read(full, encoding: 'UTF-8'))
      fm.is_a?(Hash) ? [full.sub(%r{\A#{Regexp.escape(vol_dir)}/?}, ''), fm] : nil
    end

    results, unmatched = analyze(entries, current_posts, first_posts,
                                 macros: load_macros(macros_file), accept: accept)
    puts "#{vol_dir}: bib=#{blobs.map { |_, p, _| p }.join(',')} " \
         "first_posts=#{first[0][0, 7]} (#{first[1]}) posts=#{current_posts.size} " \
         "matched=#{results.size}"
    puts "  #{format_counts(counts(results))}"
    unmatched.each { |p| puts "  no .bib entry: #{p}" }

    unless gate_passes?(results)
      results.select { |r| r.classification == :model_mismatch }.each do |r|
        warn "  MODEL MISMATCH #{r.post_path}"
      end
      warn '  gate failed: the 2017 model does not reproduce this volume; not restoring'
      return 1
    end

    written = 0
    errors = 0
    results.each do |res|
      case res.classification
      when :divergent
        warn "  REVIEW #{res.post_path} (#{res.post_id}): #{res.note}" unless res.new_abstract
      when :blocked
        warn "  BLOCKED #{res.post_path} (#{res.post_id}): #{res.note}"
      end
      next unless res.new_abstract

      label = "#{res.post_path} (#{res.classification})"
      unless fix
        puts "  would fix #{label}"
        next
      end
      full = File.join(vol_dir, res.post_path)
      updated, err = R.rewrite_post_abstract(File.read(full, encoding: 'UTF-8'), res.new_abstract)
      if err
        warn "  ERROR #{res.post_path}: #{err}"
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
    ref = %w[origin/gh-pages gh-pages].find { |r| git_ok?(dir, 'rev-parse', '--verify', '--quiet', r) }
    return { status: 'no_gh_pages' } unless ref

    first = first_posts_commit(dir, ref)
    return { status: 'no_posts' } unless first
    return { status: 'after_cutoff', first_date: first[1].to_s } if first[1] >= STRIP_BRACES_REMOVED

    row = { first_commit: first[0][0, 7], first_date: first[1].to_s }
    blobs = R.git_bib_blobs(dir)
    return row.merge(status: 'no_bib') if blobs.empty?

    entries = entries_from_blobs(blobs)
    return row.merge(status: 'no_bib_abstracts') if entries.empty?

    _, current_posts = R.git_gh_pages_posts(dir)
    results, unmatched = analyze(entries, current_posts, posts_at(dir, first[0]))
    row.merge(
      status: gate_passes?(results) ? 'eligible' : 'gate_failed',
      bib: blobs.map { |_, p, _| p },
      posts: current_posts.size,
      unmatched: unmatched.size,
      counts: counts(results).transform_keys(&:to_s),
      divergent: results.select { |r| r.classification == :divergent }.map(&:post_id),
      blocked: results.select { |r| r.classification == :blocked }.map { |r| [r.post_id, r.note] }
    )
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

    candidates = rows.reject { |_, r| %w[after_cutoff no_gh_pages no_posts].include?(r[:status]) }
    eligible = candidates.select { |_, r| r[:status] == 'eligible' }
    totals = Hash.new(0)
    eligible.each_value { |r| r[:counts].each { |k, n| totals[k.to_sym] += n } }

    puts '=== CIP-000E Fleet Brace Survey (read-only) ==='
    puts "Volumes scanned:              #{rows.size}"
    puts "Built before #{STRIP_BRACES_REMOVED}:      #{candidates.size}"
    candidates.values.group_by { |r| r[:status] }.sort.each { |s, rs| puts "  #{s.ljust(26)}#{rs.size}" }
    puts "Posts in eligible volumes:    #{format_counts(totals)}"
    puts
    puts 'Per-volume breakdown:'
    candidates.each do |vol, r|
      line = format('  %-6s %-10s %-16s', vol, r[:first_date], r[:status])
      line += " #{format_counts((r[:counts] || {}).transform_keys(&:to_sym))}" if r[:counts]
      line += " #{r[:note]}" if r[:note]
      puts line
    end
    review = eligible.reject { |_, r| r[:divergent].empty? && r[:blocked].empty? }
    unless review.empty?
      puts
      puts 'Review items in eligible volumes (survey uses no --macros file):'
      review.each do |vol, r|
        puts "  #{vol} divergent: #{r[:divergent].join(' ')}" unless r[:divergent].empty?
        r[:blocked].each { |id, note| puts "  #{vol} blocked #{id}: #{note}" }
      end
    end
    File.write(json_file, JSON.pretty_generate(rows)) if json_file
    0
  end
end

if $PROGRAM_NAME == __FILE__
  vol_dir = nil
  bib_file = nil
  macros_file = nil
  accept = []
  fleet_root = nil
  json_file = nil
  fix = false

  OptionParser.new do |opts|
    opts.banner = 'Usage: restore_abstract_braces.rb [-d VOL_DIR [--bib FILE] [--macros FILE] ' \
                  '[--accept ID,ID] [--fix]] | [--fleet-survey ROOT [--json FILE]]'
    opts.on('-d', '--dir DIR', 'Volume directory (on gh-pages)') { |v| vol_dir = v }
    opts.on('--bib FILE', 'Explicit .bib file (overrides Git history lookup)') { |v| bib_file = v }
    opts.on('--macros FILE', 'YAML map of post id to {macro: replacement}') { |v| macros_file = v }
    opts.on('--accept IDS', Array, 'Restore these reviewed divergent posts') { |v| accept = v }
    opts.on('--fix', 'Write restored abstracts in place') { fix = true }
    opts.on('--fleet-survey ROOT', 'Read-only survey across v*/r* repos under ROOT') { |v| fleet_root = v }
    opts.on('--json FILE', 'Write the fleet survey as JSON') { |v| json_file = v }
  end.parse!

  if fleet_root
    exit AbstractBraceRestorer.run_fleet_survey(fleet_root, json_file: json_file)
  elsif vol_dir
    exit AbstractBraceRestorer.run_volume(vol_dir, bib_file: bib_file, macros_file: macros_file,
                                                   accept: accept, fix: fix)
  else
    warn 'Specify either -d VOL_DIR or --fleet-survey ROOT'
    exit 2
  end
end
