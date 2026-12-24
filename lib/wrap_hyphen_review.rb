#!/usr/bin/env ruby
# frozen_string_literal: true

# =============================================================================
# wrap_hyphen_review.rb — read-only review sheet for PDF wrap-hyphen repairs
# =============================================================================
#
# Lists every decision `pmlint posts --fix` (PdfWrapHyphens.fix) would make on
# a volume's _posts, so a person can review the joins before they are pushed.
# Nothing is written to the volume.
#
# Output is TSV on stdout:
#   volume post before after action reason doubtful context
#
# doubtful is "yes" when the classifier fell back to a guess (oov long, not
# a dictionary word, a default join that is not a word), the token has a
# capital, a digit or
# maths sits next to it, or the continuation is a conjunction (a possible
# suspended prefix such as "intra- and inter-"). Doubtful rows are checked
# against the PDF; decisions to keep a hyphen are recorded in
# pdf_wrap_hyphens.yml or fleet/corrections/posts-text-artifacts.yml.
#
# Usage:
#   ruby lib/wrap_hyphen_review.rb -d VOLUME_DIR [--volume vNNN] [--doubtful]

require 'optparse'
require_relative 'pdf_wrap_hyphens'

module WrapHyphenReview
  CONTEXT = 30
  CONJUNCTIONS = %w[and or nor to].freeze

  module_function

  # Returns an array of row hashes for one post's raw text, in the order the
  # repairs are applied.
  def rows_for(text)
    rows = []
    left_rows = []
    loop do
      changed = false
      [PdfWrapHyphens::PATTERN, PdfWrapHyphens::MULTILINE_PATTERN].each do |re|
        text = text.gsub(re) do
          m = Regexp.last_match
          left = m[1]
          right = m[2]
          next m[0] if PdfWrapHyphens.suspended_hyphen?(left, right, m.post_match)

          detail = PdfWrapHyphens.decision_detail(left, right)
          leave = detail[:action] == :leave
          next m[0] if leave && left_rows.include?([left, right, m.post_match[0, 40]])

          left_rows << [left, right, m.post_match[0, 40]] if leave
          changed = true unless leave
          after = leave ? m[0] : PdfWrapHyphens.replacement_for(left, right)
          before_ctx = m.pre_match[-CONTEXT..] || m.pre_match
          after_ctx = m.post_match[0, CONTEXT]
          rows << {
            before: "#{left}- #{right}",
            after: after,
            action: detail[:action].to_s,
            reason: detail[:reason],
            doubtful: doubtful?(left, right, detail, before_ctx, after_ctx),
            context: flat("#{before_ctx}[#{left}- #{right}]#{after_ctx}")
          }
          after
        end
      end
      break unless changed
    end
    rows
  end

  def doubtful?(left, right, detail, before_ctx, after_ctx)
    reason = detail[:reason].to_s
    return true if reason.include?('oov long') || reason == 'default'
    return true if reason == 'not a dictionary word' || reason == 'unknown left compound'
    return true if detail[:action] == :leave
    # "strategies- optimizing": a lost dash more often than a compound.
    return true if reason == 'two words' && left.end_with?('s')
    return true if reason.start_with?('default') && !PdfWrapHyphens.dictionary_word?("#{left}#{right}")
    return true if "#{left}#{right}".match?(/[A-Z]/)
    return true if CONJUNCTIONS.include?(right.downcase)

    line_before = before_ctx.split("\n").last.to_s
    return true if line_before.count('$').odd?
    return true if line_before.match?(/\d\z/) || after_ctx.match?(/\A\d/)

    false
  end

  def flat(str)
    str.gsub(/\s*\n\s*/, ' ').tr("\t", ' ')
  end
end

if $PROGRAM_NAME == __FILE__
  options = { directory: nil, volume: nil, doubtful_only: false }
  OptionParser.new do |opts|
    opts.banner = 'Usage: wrap_hyphen_review.rb -d VOLUME_DIR [--volume vNNN] [--doubtful]'
    opts.on('-d', '--directory DIR', 'Volume directory (contains _posts/)') { |d| options[:directory] = d }
    opts.on('--volume VOL', 'Volume label for the first column') { |v| options[:volume] = v }
    opts.on('--doubtful', 'Only rows marked doubtful') { options[:doubtful_only] = true }
  end.parse!

  unless options[:directory] && Dir.exist?(File.join(options[:directory], '_posts'))
    warn 'ERROR: -d VOLUME_DIR with a _posts/ directory is required'
    exit 1
  end

  vol = options[:volume] || File.basename(File.expand_path(options[:directory]))
  puts %w[volume post before after action reason doubtful context].join("\t")
  Dir.glob(File.join(options[:directory], '_posts', '*.md')).sort.each do |path|
    WrapHyphenReview.rows_for(File.read(path, encoding: 'UTF-8')).each do |r|
      next if options[:doubtful_only] && !r[:doubtful]

      puts [vol, File.basename(path), r[:before], r[:after], r[:action], r[:reason],
            r[:doubtful] ? 'yes' : 'no', r[:context]].join("\t")
    end
  end
end
