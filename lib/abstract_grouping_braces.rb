# frozen_string_literal: true

require_relative 'text_field_artifacts'

# CIP-000F: leftover TeX grouping braces in published abstracts.
#
# detex_abstract decodes accents and keeps braces so math survives. Grouping
# that existed only to apply an accent then remains, so Poincar{\'e} publishes
# as Poincar{é}. This helper composes a leftover dotless-i accent and unwraps
# braces around a single decoded letter outside math.
#
# A fleet survey showed that stripping every remaining brace outside $...$
# would also rewrite undelimited math (n^{2}), sets ({0,1}), dash groups
# ({—}), and abbreviation groups ({LLM}). Those classes stay for review.
# Command-argument braces such as \emph{high} stay because markup conversion
# is out of scope.
module AbstractGroupingBraces
  MATH_RE = /\$\$.*?\$\$|\$.*?\$|\\\(.*?\\\)|\\\[.*?\\\]/m
  SCRIPT_RE = /[\^_]\{[^{}]*\}/
  PLACEHOLDER_RE = /\u0000\[(\d+)\]\u0000/
  # Single letter group. ASCII identifiers such as SQRT{T} stay braced.
  LETTER_GROUP_RE = /(?<![\^_\\])\{(\p{L}\p{M}*)\}/

  module_function

  # Same decode as detex_abstract, without the ASCII-only guard, then unwrap.
  # Intake BibTeX may still contain Unicode punctuation before tidy_bib_unicode.
  # latex-decode is loaded here so check_posts can flag published Unicode
  # abstracts without that gem; intake conversion still needs it.
  def published_form(raw)
    require_latex_decode!
    s = raw.to_s.dup.force_encoding('UTF-8')
    s = s.gsub(/\r\n?/, "\n")
    s = s.split(/(?<!\\)\\par(?:\{\}|(?![a-zA-Z]))|\n(?:[ \t]*\n)+/).map do |para|
      para.gsub(/\n\s*/, ' ').gsub(/\A[ \t]+|[ \t]+\z/, '')
    end.reject(&:empty?).join("\n\n")
    LaTeX::Decode::Base.normalize(s)
    LaTeX::Decode::Accents.decode!(s)
    LaTeX::Decode::Diacritics.decode!(s)
    LaTeX::Decode::Punctuation.decode!(s)
    LaTeX.normalize_C(s)
    unwrap(s)
  end

  def require_latex_decode!
    return if @latex_decode_loaded

    require 'latex/decode'
    require 'latex/decode/base'
    require 'latex/decode/accents'
    require 'latex/decode/diacritics'
    require 'latex/decode/punctuation'
    @latex_decode_loaded = true
  end

  def unwrap(text)
    composed, = TextFieldArtifacts.fix_dotless_i(text.to_s)
    # Accent decode leaves NFD letters inside grouping braces, and
    # LaTeX.normalize_C does not compose those while the braces remain.
    unwrap_grouping(composed).unicode_normalize(:nfc)
  end

  def leftover?(text)
    s = text.to_s
    composed, = TextFieldArtifacts.fix_dotless_i(s)
    unwrap_grouping(composed) != composed
  end

  def leftover_issues(text, field:)
    return [] if text.nil?

    s = text.to_s
    return [] if s.empty?
    return [] unless leftover?(s)

    snippet = leftover_snippet(s)
    ["#{field}: leftover TeX grouping brace(s) outside math#{snippet} — " \
     'unwrap decoded letters (e.g. Poincar{é} → Poincaré)']
  end

  def math_spans(text)
    text.to_s.scan(MATH_RE)
  end

  def math_unchanged?(before, after)
    math_spans(before) == math_spans(after)
  end

  def unwrap_grouping(text)
    slots = []
    protected = protect_non_grouping(text.to_s, slots)
    unwrapped = protected.gsub(LETTER_GROUP_RE) do |match|
      inner = Regexp.last_match(1)
      inner.ascii_only? ? match : inner
    end
    restored = restore_slots(unwrapped, slots)
    restored
  end

  def restore_slots(text, slots)
    # Later placeholders can wrap earlier ones, e.g. \emph{$k$-junta} after
    # math protection. Restore from the outside in.
    slots.each_index.reverse_each do |i|
      text = text.gsub("\u0000[#{i}]\u0000") { slots[i] }
    end
    text
  end

  def leftover_snippet(text)
    composed, = TextFieldArtifacts.fix_dotless_i(text.to_s)
    unwrapped = unwrap_grouping(composed)
    return '' if composed == unwrapped && composed == text.to_s

    idx = (0...[composed.length, unwrapped.length].max).find do |i|
      composed[i] != unwrapped[i]
    end
    return '' unless idx

    start = [idx - 12, 0].max
    sample = composed[start, 32].to_s.gsub(/\s+/, ' ')
    " (#{sample.inspect})"
  end

  def protect_non_grouping(text, slots)
    s = protect_matches(text, MATH_RE, slots)
    s = protect_matches(s, /\\[{}]/, slots)
    s = protect_matches(s, SCRIPT_RE, slots)
    protect_markup_groups(s, slots)
  end

  def protect_matches(text, regex, slots)
    text.gsub(regex) do |m|
      slots << m
      "\u0000[#{slots.size - 1}]\u0000"
    end
  end

  def protect_markup_groups(text, slots)
    out = +''
    i = 0
    len = text.length
    while i < len
      if text[i] == "\u0000"
        nxt = text.index("\u0000", i + 1)
        if nxt
          out << text[i..nxt]
          i = nxt + 1
          next
        end
      end

      if text[i] == '\\' && i + 1 < len && text[i + 1] =~ /[A-Za-z]/
        j = i + 1
        j += 1 while j < len && text[j] =~ /[A-Za-z]/
        k = j
        k += 1 while k < len && text[k] == ' '
        if k < len && (text[k] == '{' || text[k] == '[')
          chunk_end = end_of_command_args(text, j)
          slots << text[i...chunk_end]
          out << "\u0000[#{slots.size - 1}]\u0000"
          i = chunk_end
          next
        end
      end

      if text[i] == '{'
        group, nxt = balanced_group(text, i)
        if group && group.match?(/\A\{\s*\\/)
          slots << group
          out << "\u0000[#{slots.size - 1}]\u0000"
          i = nxt
          next
        end
      end

      out << text[i]
      i += 1
    end
    out
  end

  def end_of_command_args(text, i)
    len = text.length
    k = i
    k += 1 while k < len && text[k] == ' '
    while k < len && (text[k] == '{' || text[k] == '[')
      if text[k] == '{'
        group, nxt = balanced_group(text, k)
        break unless group

        k = nxt
      else
        nxt = text.index(']', k + 1)
        break unless nxt

        k = nxt + 1
      end
      n = k
      n += 1 while n < len && text[n] == ' '
      break unless n < len && (text[n] == '{' || text[n] == '[')

      k = n
    end
    k
  end

  def balanced_group(text, start)
    return [nil, start] unless text[start] == '{'

    depth = 0
    i = start
    len = text.length
    while i < len
      if text[i] == '\\' && i + 1 < len
        i += 2
        next
      end
      depth += 1 if text[i] == '{'
      depth -= 1 if text[i] == '}'
      i += 1
      return [text[start...i], i] if depth.zero?
    end
    [nil, start]
  end
end
