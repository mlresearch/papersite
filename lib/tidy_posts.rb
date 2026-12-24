#!/usr/bin/env ruby
# frozen_string_literal: true

# =============================================================================
# tidy_posts.rb — Safe non-interactive repairs for Jekyll _posts markdown
# =============================================================================
#
# Applies the same PDF/conversion artifact repairs as tidy_bibtex does for
# .bib abstracts/titles, but on published-volume _posts/*.md:
#   - PDF wrap hyphens (same-line and cross-line YAML folds)
#   - PDF extraction ligatures (U+FB00–FB06 → ASCII)
#   - Over-escaped \textbackslash{} → \
#   - Dotless i plus a combining accent ("ı́" from TeX \'{\i}) → "í"
#   - Carriage-return escapes (\r) in double-quoted values, left by CRLF
#     .bib files; written only if re-parsing shows no other change
#
# Does NOT rewrite YAML schema, author shapes, or titles. Read check_posts
# after running this (pmlint posts --fix does that).
#
# Usage:
#   ruby tidy_posts.rb -d VOLUME_DIR
#   ruby tidy_posts.rb -d VOLUME_DIR file1.md file2.md
#   ruby tidy_posts.rb -d VOLUME_DIR --changed [--base REF]
#   ruby tidy_posts.rb -d VOLUME_DIR --only cr      (one repair kind per commit)
#
# Exit: 0 if no fatal errors (including when nothing needed fixing).

require 'optparse'
require 'open3'
require 'yaml'
require 'date'
require_relative 'pdf_wrap_hyphens'
require_relative 'text_field_artifacts'

class PostsTidy
  def initialize(options)
    @options = options
    @vol_dir = File.expand_path(options[:directory])
    @quiet = options[:quiet]
  end

  def run
    posts_dir = File.join(@vol_dir, '_posts')
    unless Dir.exist?(posts_dir)
      warn "ERROR: _posts/ not found under #{@vol_dir}"
      return 1
    end

    files = resolve_files(posts_dir)
    if files.empty?
      warn 'ERROR: No _posts/*.md files to tidy'
      return 1
    end

    totals = { files: 0, wrap: 0, lig: 0, tbs: 0, dotless: 0, cr: 0 }
    @cr_refused = 0
    files.each do |path|
      stats = tidy_file(path)
      next if stats.nil?

      totals[:files] += 1
      totals.each_key { |k| totals[k] += stats[k] unless k == :files }
      unless @quiet
        rel = path.sub(%r{\A#{Regexp.escape(@vol_dir)}/?}, '')
        puts "  fixed #{rel} (wrap=#{stats[:wrap]} lig=#{stats[:lig]} tbs=#{stats[:tbs]} dotless=#{stats[:dotless]} cr=#{stats[:cr]})"
      end
    end

    unless @quiet
      puts "tidy_posts: files=#{totals[:files]} wrap=#{totals[:wrap]} " \
           "lig=#{totals[:lig]} tbs=#{totals[:tbs]} dotless=#{totals[:dotless]} cr=#{totals[:cr]}"
    end
    @cr_refused.zero? ? 0 : 1
  end

  # An unescaped \r (an even number of backslashes before it) other than \r{u}.
  # A CR that ran straight into the next word ("HiggsML\rChallenge",
  # "great\rclinical") stood for a line break, so it becomes a space; when r
  # plus the following letters is a TeX command whose backslash was never
  # doubled ("$\rho$"), or the letters are not a word, it is left for a
  # corrections entry.
  CR_ESCAPE_RE = /(?<!\\)((?:\\\\)*)\\r(?![{\\])/
  TEX_R_COMMANDS = %w[
    rho right rangle rceil rfloor rbrace rbrack rvert rVert rm rmfamily rule
    ref relax raisebox rightarrow rightharpoonup rightleftharpoons rq rbrace
    renewcommand rparen
  ].freeze
  FRONTMATTER_RE = /\A---\s*\n(.*?\n)---\s*(?:\n|\z)/m

  def self.cr_replacement(match)
    rest = match.post_match
    return match[1] if rest.match?(/\A(?:[\s"]|\z)/)

    word = rest[/\A[a-z]+/]
    return "#{match[1]} " if word.nil?
    return nil if TEX_R_COMMANDS.include?("r#{rest[/\A[A-Za-z]+/]}")
    return nil unless PdfWrapHyphens.dictionary_word?(word)

    "#{match[1]} "
  end

  def self.load_frontmatter(text)
    m = FRONTMATTER_RE.match(text)
    return nil unless m

    YAML.safe_load(m[1], permitted_classes: [Date, Time, Symbol], aliases: true)
  rescue Psych::Exception
    nil
  end

  # Expected parse after the repair, with whitespace runs collapsed: removing a
  # CR can let YAML fold trailing spaces it previously kept.
  def self.strip_cr(node)
    case node
    when String then node.gsub(/\r(?=\S)/, ' ').delete("\r").gsub(/\s+/, ' ')
    when Array then node.map { |v| strip_cr(v) }
    when Hash then node.transform_values { |v| strip_cr(v) }
    else node
    end
  end

  # Returns [text, count]. Leaves text unchanged (count nil) when removing the
  # escapes would change anything other than the carriage returns and the
  # spacing around them.
  def self.remove_cr_escapes(text)
    return [text, 0] unless text.match?(CR_ESCAPE_RE)

    before = load_frontmatter(text)
    n = 0
    fixed = text.gsub(CR_ESCAPE_RE) do
      m = Regexp.last_match
      replacement = cr_replacement(m)
      next m[0] if replacement.nil?

      n += 1
      replacement
    end
    return [text, 0] if n.zero?

    after = load_frontmatter(fixed)
    return [text, nil] if before.nil? || after == before ||
                          strip_cr(after) != strip_cr(before)

    [fixed, n]
  end

  private

  def resolve_files(posts_dir)
    if @options[:explicit_files] && !@options[:explicit_files].empty?
      return @options[:explicit_files].map { |f| File.expand_path(f, @vol_dir) }
    end

    if @options[:changed]
      return changed_post_files(posts_dir)
    end

    Dir.glob(File.join(posts_dir, '*.md')).sort
  end

  def changed_post_files(posts_dir)
    base = @options[:base] || ENV['PMLINT_DIFF_BASE'] || 'HEAD^'
    Dir.chdir(@vol_dir) do
      out, status = Open3.capture2('git', 'diff', '--name-only', '--diff-filter=ACMR', base, '--', '_posts/')
      unless status.success?
        warn "ERROR: git diff against #{base.inspect} failed"
        return []
      end
      paths = out.split("\n").map(&:strip).reject(&:empty?)
      paths = paths.select { |p| p.start_with?('_posts/') && p.end_with?('.md') }
      paths.map { |p| File.join(@vol_dir, p) }
    end
  end

  def repair?(kind)
    @options[:only].nil? || @options[:only].include?(kind)
  end

  def tidy_file(path)
    return nil unless File.file?(path)

    raw = File.read(path, encoding: 'UTF-8')
    fixed = raw
    wrap_n = lig_n = tbs_n = dotless_n = cr_n = 0
    fixed, wrap_n = PdfWrapHyphens.fix(fixed) if repair?(:wrap)

    if repair?(:lig)
      fixed = fixed.chars.map do |c|
        info = TextFieldArtifacts::PDF_EXTRACTION_LIGATURES[c.ord]
        if info
          lig_n += 1
          info[1]
        else
          c
        end
      end.join
    end

    if repair?(:tbs)
      fixed = fixed.gsub(TextFieldArtifacts::TEXTBACKSLASH_RE) do
        tbs_n += 1
        '\\'
      end
    end

    fixed, dotless_n = TextFieldArtifacts.fix_dotless_i(fixed) if repair?(:dotless)

    fixed, cr_n = self.class.remove_cr_escapes(fixed) if repair?(:cr)
    if cr_n.nil?
      @cr_refused += 1
      warn "WARN: #{path}: \\r escapes not removed; re-parse showed other changes"
      cr_n = 0
    end

    return nil if [wrap_n, lig_n, tbs_n, dotless_n, cr_n].all?(&:zero?)

    File.write(path, fixed)
    { wrap: wrap_n, lig: lig_n, tbs: tbs_n, dotless: dotless_n, cr: cr_n }
  end
end

options = {
  directory: nil,
  changed: false,
  base: nil,
  quiet: false,
  only: nil,
  explicit_files: []
}

REPAIR_KINDS = %i[wrap lig tbs dotless cr].freeze

parser = OptionParser.new do |opts|
  opts.banner = 'Usage: tidy_posts.rb -d DIRECTORY [--changed] [--base REF] [--only KINDS] [--quiet] [FILES...]'
  opts.on('--only KINDS', 'Comma-separated subset of wrap,lig,tbs,dotless,cr (default all)') do |k|
    options[:only] = k.split(',').map { |s| s.strip.to_sym }
    bad = options[:only] - REPAIR_KINDS
    abort "ERROR: unknown --only kind(s): #{bad.join(', ')}" unless bad.empty?
  end
  opts.on('-d', '--directory DIR', 'Volume directory (contains _posts/)') { |d| options[:directory] = d }
  opts.on('--changed', 'Only posts changed vs --base / PMLINT_DIFF_BASE / HEAD^') { options[:changed] = true }
  opts.on('--base REF', 'Git ref for --changed') { |b| options[:base] = b }
  opts.on('--quiet', 'Suppress per-file and summary output') { options[:quiet] = true }
  opts.on('-h', '--help', 'Show this help') { puts opts; exit }
end

parser.parse!
options[:explicit_files] = ARGV.dup

unless options[:directory]
  warn 'ERROR: --directory is required'
  warn parser
  exit 1
end

unless Dir.exist?(options[:directory])
  warn "ERROR: Directory '#{options[:directory]}' does not exist"
  exit 1
end

exit PostsTidy.new(options).run
