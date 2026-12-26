#!/usr/bin/env ruby
# frozen_string_literal: true

# =============================================================================
# restore_abstract_paragraphs.rb — CIP-000D retrospective paragraph restoration
# =============================================================================
#
# Recovers paragraph breaks ("\n\n") in published _posts/*.md abstracts that
# were flattened to spaces by bibtex-ruby's default `strip: true` option at
# volume creation time, without clobbering post-publication gh-pages edits.
#
# Modes:
#   1. Single volume (working tree on gh-pages; read-only by default):
#        ruby lib/restore_abstract_paragraphs.rb -d VOLUME_DIR [--bib FILE]
#        ruby lib/restore_abstract_paragraphs.rb -d VOLUME_DIR [--bib FILE] --fix
#
#   2. Read-only fleet survey across volume Git objects (never touches checkouts):
#        ruby lib/restore_abstract_paragraphs.rb --fleet-survey ~/mlresearch
#
# Safety invariant (--fix):
#   Re-parses the post's YAML front matter after rewriting only the `abstract`
#   scalar and refuses to write unless every non-abstract key is unchanged and
#   `after['abstract'] == expected_abstract`.

require 'optparse'
require 'open3'
require 'yaml'
require 'date'
require 'logger'
require 'bibtex'
require_relative 'mlresearch'

BibTeX.log.level = Logger::FATAL if BibTeX.respond_to?(:log) && BibTeX.log

module AbstractParagraphRestorer
  FRONTMATTER_RE = /\A(---\s*\n)(.*?\n)(---\s*(?:\n|\z))/m
  ANCHOR_CHARS = 25
  ANCHOR_FALLBACK_CHARS = 15

  Candidate = Struct.new(
    :bib_key, :title, :firstpage, :legacy_flat, :restored, keyword_init: true
  )

  PostResult = Struct.new(
    :post_path, :post_id, :bib_key, :classification, :new_abstract, :note,
    keyword_init: true
  )

  module_function

  def load_frontmatter(text)
    m = FRONTMATTER_RE.match(text)
    return nil unless m

    YAML.safe_load(m[2], permitted_classes: [Date, Time, Symbol], aliases: true)
  rescue Psych::Exception
    nil
  end

  # Scan top-level BibTeX blocks (`@type{...}`) using balanced braces so huge
  # conference .bib files can be filtered in milliseconds and malformed sibling
  # entries do not prevent parsing valid multi-paragraph entries.
  def slice_bibtex_blocks(text)
    blocks = []
    pos = 0
    len = text.length
    while (m = text.match(/@([A-Za-z]+)\s*\{/, pos))
      type = m[1].downcase
      start = m.begin(0)
      i = m.end(0)
      depth = 1
      while i < len && depth.positive?
        ch = text.getbyte(i)
        if ch == 0x5C # backslash
          i += 2
          next
        elsif ch == 0x7B # {
          depth += 1
        elsif ch == 0x7D # }
          depth -= 1
        end
        i += 1
      end
      blocks << [type, text.slice(start, i - start)] if depth.zero?
      pos = i
    end
    blocks
  end

  def entry_abstract_span(entry_text)
    m = entry_text.match(/^\s*abstract\s*=\s*([{"])/im)
    return nil unless m

    delim = m[1]
    i = m.end(0)
    len = entry_text.length
    if delim == '{'
      depth = 1
      while i < len && depth.positive?
        ch = entry_text.getbyte(i)
        if ch == 0x5C
          i += 2
          next
        elsif ch == 0x7B
          depth += 1
        elsif ch == 0x7D
          depth -= 1
        end
        i += 1
      end
      depth.zero? ? entry_text.slice(m.end(0), i - m.end(0) - 1) : nil
    else
      while i < len
        ch = entry_text.getbyte(i)
        if ch == 0x5C
          i += 2
          next
        elsif ch == 0x22 # "
          return entry_text.slice(m.end(0), i - m.end(0))
        end
        i += 1
      end
      nil
    end
  end

  # Quick check before invoking BibTeX.parse: does any @inproceedings abstract
  # in +raw_bib+ contain a blank line or \par?
  def bib_may_have_paragraphs?(raw_bib)
    clean_lf = raw_bib.dup.force_encoding('UTF-8')
    clean_lf = clean_lf.scrub unless clean_lf.valid_encoding?
    clean_lf = clean_lf.gsub(/\r\n?/, "\n")
    return false unless clean_lf.match?(MLResearch::PARAGRAPH_BREAK_RE)

    slice_bibtex_blocks(clean_lf).any? do |type, block|
      next false unless type == 'inproceedings'

      span = entry_abstract_span(block)
      span && span.match?(MLResearch::PARAGRAPH_BREAK_RE)
    end
  end

  # Parse only the multi-paragraph @inproceedings entries (plus @string macros)
  # from +raw_bib+ and return Candidate structs.
  def extract_candidates(raw_bib)
    clean_lf = raw_bib.dup.force_encoding('UTF-8')
    clean_lf = clean_lf.scrub unless clean_lf.valid_encoding?
    clean_lf = clean_lf.gsub(/\r\n?/, "\n")
    return [] unless clean_lf.match?(MLResearch::PARAGRAPH_BREAK_RE)

    strings = []
    entry_blocks = []
    slice_bibtex_blocks(clean_lf).each do |type, block|
      if type == 'string'
        strings << block
      elsif type == 'inproceedings'
        span = entry_abstract_span(block)
        entry_blocks << block if span && span.match?(MLResearch::PARAGRAPH_BREAK_RE)
      end
    end
    return [] if entry_blocks.empty?

    strings_prefix = strings.empty? ? '' : "#{strings.join("\n")}\n"
    candidates = []

    entry_blocks.each do |block|
      bib_preserve = BibTeX.parse("#{strings_prefix}#{block}", strip: false)
      entry = (bib_preserve['@inproceedings'] || []).first
      next unless entry

      entry.replace(bib_preserve.q('@string'))
      entry.join
      raw_abs = entry[:abstract]&.to_s
      next if raw_abs.nil? || raw_abs.strip.empty?
      next unless raw_abs.match?(MLResearch::PARAGRAPH_BREAK_RE)

      restored = safe_detex_abstract(MLResearch.fold_paragraphs(raw_abs))
      next unless restored.include?("\n\n")

      leg_raw = raw_abs.gsub(/\n\s*/, ' ')
      legacy_flat = safe_detex_abstract(leg_raw, fold: false)

      title_raw = entry[:title]&.to_s
      title = title_raw && !title_raw.strip.empty? ? safe_detex(title_raw) : ''
      pages_raw = entry[:pages]&.to_s || ''
      firstpage = pages_raw.split('-').first&.strip

      candidates << Candidate.new(
        bib_key: entry.key.to_s,
        title: title,
        firstpage: firstpage,
        legacy_flat: legacy_flat,
        restored: restored
      )
    rescue StandardError
      next
    end
    candidates
  end

  # Like MLResearch.detex_abstract, but tolerates pre-cleaned Unicode in older
  # .bib files rather than raising on non-ASCII characters.
  def safe_detex_abstract(str, fold: true)
    s = str.dup.force_encoding('UTF-8')
    s = MLResearch.fold_paragraphs(s) if fold
    LaTeX::Decode::Base.normalize(s)
    LaTeX::Decode::Accents.decode!(s)
    LaTeX::Decode::Diacritics.decode!(s)
    LaTeX::Decode::Punctuation.decode!(s)
    LaTeX.normalize_C(s)
    AbstractGroupingBraces.unwrap(s)
  end

  def decode_symbols_and_greek(str)
    s = str.dup.force_encoding('UTF-8')
    LaTeX::Decode::Symbols.decode!(s)
    LaTeX::Decode::Greek.decode!(s)
    LaTeX.normalize_C(s)
  end

  def strip_braces_copy(str)
    s = str.dup.force_encoding('UTF-8')
    LaTeX::Decode::Base.strip_braces(s)
    s
  end

  def safe_detex(str)
    MLResearch.detex(str)
  rescue StandardError
    MLResearch.fold_line_wraps(str)
  end

  def norm_space(str)
    str.to_s.gsub(/\r ?/, ' ').gsub(/\s+/, ' ').strip
  end

  # Match a Candidate to a single [path, fm] pair from +posts+ (Array of [path, fm]).
  # Returns [matched_pair_or_nil, ambiguity_note_or_nil].
  def match_post(cand, posts)
    cand_norm = norm_space(cand.legacy_flat)

    by_abs = posts.select do |_path, fm|
      fm['abstract'].is_a?(String) && norm_space(fm['abstract']) == cand_norm
    end
    return [by_abs.first, nil] if by_abs.size == 1

    unless cand.title.empty?
      t_norm = norm_space(cand.title).downcase
      by_title = posts.select do |_path, fm|
        norm_space(fm['title']).downcase == t_norm
      end
      return [by_title.first, nil] if by_title.size == 1
    end

    by_id = posts.select { |_path, fm| fm['id'].to_s == cand.bib_key }
    return [by_id.first, nil] if by_id.size == 1

    # Fallback: high prefix+suffix match on abstract within the volume
    paras = cand.restored.split("\n\n")
    head_anchor = paras.first[0, 40]
    tail_anchor = paras.last[-40, 40] || paras.last
    by_ends = posts.select do |_path, fm|
      a = norm_space(fm['abstract'])
      a.start_with?(norm_space(head_anchor)) && a.end_with?(norm_space(tail_anchor))
    end
    return [by_ends.first, nil] if by_ends.size == 1

    [nil, "no unique post match (by_abs=#{by_abs.size}, by_id=#{by_id.size})"]
  end

  # Classify a matched post against +cand+ and compute the updated abstract.
  # Classifications:
  #   :already_paragraphs — post already contains "\n\n"
  #   :case_a_unedited    — post abstract matches legacy flattened output
  #   :case_c_spliced     — post was edited on gh-pages, but every paragraph
  #                         boundary anchor matched uniquely and was spliced
  #   :case_d_review      — post was edited near a paragraph boundary; needs review
  def classify_and_restore(cand, post_path, fm)
    current = fm['abstract']
    unless current.is_a?(String) && !current.strip.empty?
      return PostResult.new(
        post_path: post_path, post_id: fm['id'], bib_key: cand.bib_key,
        classification: :case_d_review, note: 'post has no string abstract'
      )
    end

    if current.include?("\n\n") || current.match?(/<(?:br|p|ul|ol|div)\b/i)
      return PostResult.new(
        post_path: post_path, post_id: fm['id'], bib_key: cand.bib_key,
        classification: :already_paragraphs, new_abstract: current
      )
    end

    if current.match?(/\\begin\{?(?:enumerate|itemize)/)
      return PostResult.new(
        post_path: post_path, post_id: fm['id'], bib_key: cand.bib_key,
        classification: :case_d_review, note: 'contains raw LaTeX list environment'
      )
    end

    cur_no_cr = current.gsub(/\r ?/, ' ').gsub("\r", '')
    if cur_no_cr.strip == cand.legacy_flat.strip || norm_space(current) == norm_space(cand.legacy_flat)
      return PostResult.new(
        post_path: post_path, post_id: fm['id'], bib_key: cand.bib_key,
        classification: :case_a_unedited, new_abstract: cand.restored
      )
    end

    spliced, err = splice_paragraph_breaks(current, cand.restored)
    if err
      # Pre-2018 volumes built with bibtex2yaml.rb also decoded Greek/math
      # symbols and sometimes stripped braces in abstracts (e.g. \alpha -> α,
      # \textsc{Best-Set} -> \textscBest-Set). Try those anchor projections
      # while still splicing into +current+ intact.
      sym_restored = decode_symbols_and_greek(cand.restored)
      spliced, err = splice_paragraph_breaks(current, sym_restored) if sym_restored != cand.restored
      if err
        unbraced = strip_braces_copy(sym_restored)
        spliced, err = splice_paragraph_breaks(current, unbraced) if unbraced != sym_restored
      end
    end
    if err.nil?
      PostResult.new(
        post_path: post_path, post_id: fm['id'], bib_key: cand.bib_key,
        classification: :case_c_spliced, new_abstract: spliced
      )
    else
      PostResult.new(
        post_path: post_path, post_id: fm['id'], bib_key: cand.bib_key,
        classification: :case_d_review, note: err
      )
    end
  end

  # Insert "\n\n" at each paragraph boundary from +restored+ into +current+
  # when every boundary's left/right context anchor appears uniquely separated
  # by horizontal/single-line whitespace in +current+.
  def splice_paragraph_breaks(current, restored)
    paras = restored.split("\n\n")
    return [current, 'no paragraph breaks in restored'] if paras.size < 2

    working = current.gsub(/\r\n?/, "\n").gsub(/[ \t]*\n[ \t]*/, ' ').strip
    (0...(paras.size - 1)).each do |idx|
      matched_re = nil
      matched_left = nil
      matched_right = nil
      [ANCHOR_CHARS, ANCHOR_FALLBACK_CHARS].each do |win|
        left_tail  = paras[idx][-win, win] || paras[idx]
        right_head = paras[idx + 1][0, win] || paras[idx + 1]
        re = /#{Regexp.escape(left_tail)}(?:[ \t]*\\newline[ \t]+|[ \t]+)#{Regexp.escape(right_head)}/
        hits = working.to_enum(:scan, re).map { Regexp.last_match.begin(0) }
        if hits.size == 1
          matched_re = re
          matched_left = left_tail
          matched_right = right_head
          break
        end
      end
      return [nil, "boundary #{idx + 1} anchor did not match uniquely"] unless matched_re

      working = working.sub(matched_re) { "#{matched_left}\n\n#{matched_right}" }
    end
    [working, nil]
  end

  # Surgically replace only the top-level `abstract:` key in +post_text+ with a
  # YAML block literal scalar, then verify by re-parsing that every other key is
  # unchanged and `abstract` equals +new_abstract+.
  def rewrite_post_abstract(post_text, new_abstract)
    m = FRONTMATTER_RE.match(post_text)
    return [nil, 'missing frontmatter fences'] unless m

    before = load_frontmatter(post_text)
    return [nil, 'unparseable frontmatter before edit'] unless before.is_a?(Hash)

    lines = m[2].lines
    start_idx = lines.index { |l| l.match?(/\Aabstract:[ \t]*(?:\S|\z)/) }
    return [nil, 'top-level abstract key not found'] if start_idx.nil?

    end_idx = start_idx + 1
    while end_idx < lines.size
      line = lines[end_idx]
      # Continuation lines of a YAML scalar or blank lines inside block/quoted
      # scalars are indented (or empty); the next top-level key starts at col 0.
      break if line.match?(/\A[A-Za-z0-9_-]+:/) || line.start_with?('#')

      end_idx += 1
    end

    block_yaml = { 'abstract' => new_abstract }.to_yaml
                                               .sub(/\A---\s*\n/, '')
    new_fm_body = (lines[0...start_idx] + [block_yaml] + lines[end_idx..]).join
    updated = "#{m[1]}#{new_fm_body}#{m[3]}#{post_text[m.end(0)..]}"

    after = load_frontmatter(updated)
    return [nil, 'unparseable frontmatter after edit'] unless after.is_a?(Hash)

    expected = before.merge('abstract' => new_abstract)
    return [nil, 're-parse mismatch on frontmatter keys'] unless after == expected

    [updated, nil]
  end

  # Locate the best .bib blob(s) in a volume Git repository's history.
  # Prefers *_clean*.bib over raw *.bib in the most recent commit that added or
  # modified .bib files.
  def git_bib_blobs(repo_dir)
    out, status = Open3.capture2(
      'git', '-C', repo_dir, 'log', '--all', '--diff-filter=AM',
      '--format=COMMIT %H', '--name-only', '--', '*.bib'
    )
    return [] unless status.success?

    seen_paths = {}
    commits_paths = []
    cur_sha = nil
    out.each_line do |line|
      line = line.strip
      next if line.empty?

      if line.start_with?('COMMIT ')
        cur_sha = line.sub('COMMIT ', '')
      elsif cur_sha && line.end_with?('.bib') && !line.include?('/') && !seen_paths[line]
        seen_paths[line] = true
        commits_paths << [cur_sha, line]
      end
    end
    return [] if commits_paths.empty?

    # Drop raw foo.bib when foo_clean*.bib also exists in history so cleaned
    # LaTeX matches _posts rather than duplicating every entry.
    all_paths = commits_paths.map(&:last)
    chosen = commits_paths.reject do |_, p|
      !p.include?('clean') && all_paths.any? { |other| other != p && other.include?('clean') }
    end

    chosen.filter_map do |sha, path|
      blob, ok = Open3.capture2('git', '-C', repo_dir, 'show', "#{sha}:#{path}")
      ok.success? ? [sha, path, blob] : nil
    end
  end

  # Read all _posts/*.md from a Git ref (`origin/gh-pages` or `gh-pages`) via
  # `git cat-file --batch` without checking out or modifying the working tree.
  def git_gh_pages_posts(repo_dir)
    ref = %w[origin/gh-pages gh-pages].find do |r|
      _, ok = Open3.capture2('git', '-C', repo_dir, 'rev-parse', '--verify', '--quiet', r)
      ok.success?
    end
    return [nil, []] unless ref

    ls_out, ok = Open3.capture2('git', '-C', repo_dir, 'ls-tree', '--name-only', ref, '_posts/')
    return [ref, []] unless ok.success?

    paths = ls_out.lines.map(&:strip).select { |p| p.end_with?('.md', '.markdown') }
    return [ref, []] if paths.empty?

    specs = paths.map { |p| "#{ref}:#{p}\n" }.join
    batch_out, ok = Open3.capture2('git', '-C', repo_dir, 'cat-file', '--batch', stdin_data: specs, binmode: true)
    return [ref, []] unless ok.success?

    posts = []
    pos = 0
    paths.each do |path|
      nl = batch_out.index("\n", pos)
      break unless nl

      header = batch_out[pos...nl]
      parts = header.split(' ')
      pos = nl + 1
      next if parts[1] == 'missing'

      size = parts[2].to_i
      content = batch_out.byteslice(pos, size).force_encoding('UTF-8')
      pos += size + 1 # trailing LF after object
      fm = load_frontmatter(content)
      posts << [path, fm] if fm.is_a?(Hash)
    end
    [ref, posts]
  end

  def dedupe_candidates(blobs)
    seen = {}
    out = []
    blobs.each do |_sha, _path, raw_bib|
      extract_candidates(raw_bib).each do |cand|
        next if seen[cand.bib_key]

        seen[cand.bib_key] = true
        out << cand
      end
    end
    out
  end

  def analyze_candidates(candidates, posts)
    candidates.map do |cand|
      matched, match_err = match_post(cand, posts)
      if matched.nil?
        PostResult.new(
          post_path: nil, post_id: nil, bib_key: cand.bib_key,
          classification: :case_d_review, note: match_err
        )
      else
        classify_and_restore(cand, matched[0], matched[1])
      end
    end
  end

  def run_volume(vol_dir, bib_file: nil, fix: false)
    blobs = if bib_file
              [['FILE', bib_file, File.binread(bib_file)]]
            else
              git_bib_blobs(vol_dir)
            end
    if blobs.empty?
      puts "#{vol_dir}: no .bib found in Git history (or pass --bib)"
      return 0
    end

    candidates = dedupe_candidates(blobs)
    if candidates.empty?
      puts "#{vol_dir}: 0 multi-paragraph .bib abstracts"
      return 0
    end

    post_files = Dir.glob(File.join(vol_dir, '_posts', '*.{md,markdown}')).sort
    posts = post_files.filter_map do |full_path|
      rel = full_path.sub(%r{\A#{Regexp.escape(vol_dir)}/?}, '')
      fm = load_frontmatter(File.read(full_path, encoding: 'UTF-8'))
      fm.is_a?(Hash) ? [rel, fm] : nil
    end

    results = analyze_candidates(candidates, posts)
    counts = results.group_by(&:classification).transform_values(&:size)
    puts "#{vol_dir}: candidates=#{candidates.size} " \
         "already=#{counts[:already_paragraphs] || 0} " \
         "case_a=#{counts[:case_a_unedited] || 0} " \
         "case_c=#{counts[:case_c_spliced] || 0} " \
         "case_d=#{counts[:case_d_review] || 0}"

    written = 0
    errors = 0
    results.each do |res|
      case res.classification
      when :case_a_unedited, :case_c_spliced
        if fix
          full_path = File.join(vol_dir, res.post_path)
          updated, err = rewrite_post_abstract(File.read(full_path, encoding: 'UTF-8'), res.new_abstract)
          if err
            warn "  ERROR #{res.post_path}: #{err}"
            errors += 1
          else
            File.write(full_path, updated, encoding: 'UTF-8')
            written += 1
            puts "  fixed #{res.post_path} (#{res.classification})"
          end
        else
          puts "  would fix #{res.post_path} (#{res.classification})"
        end
      when :case_d_review
        warn "  REVIEW #{res.post_path || res.bib_key}: #{res.note}"
      end
    end

    puts "  wrote #{written} post(s)" if fix
    errors.zero? ? 0 : 1
  end

  def run_fleet_survey(root_dir)
    vol_dirs = Dir.glob(File.join(root_dir, '{v,r}[0-9]*'))
                  .select { |d| File.basename(d).match?(/\A[vr]\d+\z/) && File.directory?(File.join(d, '.git')) }
                  .sort_by { |d| [File.basename(d)[0], File.basename(d)[1..].to_i] }

    totals = Hash.new(0)
    review_items = []
    affected_volumes = []

    vol_dirs.each do |dir|
      vol = File.basename(dir)
      totals[:volumes_scanned] += 1
      blobs = git_bib_blobs(dir)
      if blobs.empty?
        totals[:volumes_no_bib] += 1
        next
      end

      next unless blobs.any? { |_, _, raw| bib_may_have_paragraphs?(raw) }

      candidates = dedupe_candidates(blobs)
      next if candidates.empty?

      _ref, posts = git_gh_pages_posts(dir)
      if posts.empty?
        totals[:volumes_no_gh_pages] += 1
        next
      end

      results = analyze_candidates(candidates, posts)
      counts = results.group_by(&:classification).transform_values(&:size)
      results.each do |r|
        totals[r.classification] += 1
        review_items << [vol, r.post_path || r.bib_key, r.note] if r.classification == :case_d_review
      end
      totals[:candidates] += candidates.size
      totals[:volumes_with_candidates] += 1
      affected_volumes << [vol, candidates.size, counts]
    end

    puts "=== CIP-000D Fleet Retrospective Survey (read-only) ==="
    puts "Volumes scanned:          #{totals[:volumes_scanned]}"
    puts "Volumes with no .bib:     #{totals[:volumes_no_bib]}"
    puts "Volumes with candidates:  #{totals[:volumes_with_candidates]}"
    puts "Total .bib para entries:  #{totals[:candidates]}"
    puts "  already_paragraphs:     #{totals[:already_paragraphs]}"
    puts "  case_a_unedited:        #{totals[:case_a_unedited]}"
    puts "  case_c_spliced:         #{totals[:case_c_spliced]}"
    puts "  case_d_review:          #{totals[:case_d_review]}"
    puts
    puts "Per-volume breakdown:"
    affected_volumes.each do |vol, n, c|
      puts format(
        '  %-6s total=%-4d already=%-3d case_a=%-4d case_c=%-3d case_d=%-3d',
        vol, n, c[:already_paragraphs] || 0, c[:case_a_unedited] || 0,
        c[:case_c_spliced] || 0, c[:case_d_review] || 0
      )
    end
    unless review_items.empty?
      puts
      puts "Case D manual-review items (#{review_items.size}):"
      review_items.each do |vol, target, note|
        puts "  #{vol} #{target}: #{note}"
      end
    end
    0
  end
end

if $PROGRAM_NAME == __FILE__
  vol_dir = nil
  bib_file = nil
  fleet_root = nil
  fix = false

  OptionParser.new do |opts|
    opts.banner = 'Usage: restore_abstract_paragraphs.rb [-d VOL_DIR [--bib FILE] [--fix]] | [--fleet-survey ROOT]'
    opts.on('-d', '--dir DIR', 'Volume directory (on gh-pages)') { |v| vol_dir = v }
    opts.on('--bib FILE', 'Explicit .bib file (overrides Git history lookup)') { |v| bib_file = v }
    opts.on('--fix', 'Write restored abstracts in place') { fix = true }
    opts.on('--fleet-survey ROOT', 'Read-only survey across v*/r* repos under ROOT') { |v| fleet_root = v }
  end.parse!

  if fleet_root
    exit AbstractParagraphRestorer.run_fleet_survey(fleet_root)
  elsif vol_dir
    exit AbstractParagraphRestorer.run_volume(vol_dir, bib_file: bib_file, fix: fix)
  else
    warn 'Specify either -d VOL_DIR or --fleet-survey ROOT'
    exit 2
  end
end

