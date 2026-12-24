# frozen_string_literal: true

require 'set'
require_relative 'pdf_wrap_hyphens'

# Shared detectors for PDF / conversion artifacts in free-text fields
# (BibTeX abstract/title, or Jekyll _posts YAML abstract/title/author strings).
#
# Used by check_volume (intake .bib) and check_posts (published correction path)
# so both gates catch the same corruption classes.
module TextFieldArtifacts
  TEXTBACKSLASH_RE = /\\textbackslash(?:\{\}|(?![a-zA-Z]))/

  # Alphabetic Presentation Forms commonly emitted by PDF text extractors.
  PDF_EXTRACTION_LIGATURES = {
    0xFB00 => ['ﬀ', 'ff'],
    0xFB01 => ['ﬁ', 'fi'],
    0xFB02 => ['ﬂ', 'fl'],
    0xFB03 => ['ﬃ', 'ffi'],
    0xFB04 => ['ﬄ', 'ffl'],
    0xFB05 => ['ﬅ', 'st'],
    0xFB06 => ['ﬆ', 'st'],
  }.freeze

  # Commands whose argument is a braced group. When a conversion over-escapes a
  # field, these show up as \\textit\{...\} or \mathbb\{R\} (instead of
  # \textit{...} / \mathbb{R}).
  BRACE_ARG_COMMANDS = %w[
    text textit textbf texttt textsc textrm textsf textcolor textsl emph em
    mathcal mathbb mathrm mathbf mathit mathsf mathtt mathfrak mathscr
    operatorname boldsymbol mbox underline overline url href frac sqrt
    hat tilde bar vec
  ].freeze

  # Evidence that +\{+ / +\}+ are conversion artifacts rather than literal braces:
  #   * a brace-argument command followed by \{   (\\textit\{, \mathbb\{)
  #   * a sub/superscript followed by \{          (T^\{-1\}, D\_\{i\})
  #   * \{ opening a group with a doubled command (\{\\em ...\})
  # A literal brace such as \{$architecture, accuracy$\} or $\{x : x > 0\}$ has
  # none of these and is valid LaTeX, so it must not be flagged.
  ESCAPED_BRACE_ARTIFACT_RE = /
    \\+(?:#{BRACE_ARG_COMMANDS.join('|')})\\\{
    | [\^_]\\\{
    | \\\{\\\\
  /x

  # LaTeX control words that are valid in person names: special letters and
  # accent commands. Anything else (e.g. \lo, \ssens) is a special-character
  # command run into the following letters because it was not braced.
  # Special-letter commands take no argument, so they need braces ({\l}o).
  NAME_LETTER_COMMANDS = %w[
    ss SS aa AA ae AE oe OE l L o O i j
    dh DH th TH ng NG dj DJ
  ].freeze
  NAME_CONTROL_WORDS = (
    NAME_LETTER_COMMANDS +
    %w[c v H u k r b d t] +                          # accent commands
    %w[textquotesingle textquoteright textquoteleft] # apostrophes (O'Bray)
  ).to_set.freeze

  module_function

  # True when +text+ shows over-escaped braces (conversion artifact) as opposed to
  # deliberately escaped literal braces.
  def brace_artifacts?(text)
    text.match?(ESCAPED_BRACE_ARTIFACT_RE)
  end

  # \$ before a digit is a literal currency amount (\$0.20). It is valid LaTeX,
  # and on the site MathJax (processEscapes) shows it as "$"; unescaping it
  # would open inline math instead.
  CURRENCY_DOLLAR_RE = /\\\$(?=\d)/

  def strip_currency_dollars(text)
    text.gsub(CURRENCY_DOLLAR_RE, '')
  end

  # Scan +text+ and return human-readable issue strings (no leading indent).
  # +field+ is a label such as "abstract" or "title".
  def issues_in(text, field:)
    return [] if text.nil?

    s = text.to_s
    return [] if s.empty?

    issues = []
    issues.concat(wrap_hyphen_issues(s, field))
    issues.concat(textbackslash_issues(s, field))
    issues.concat(ligature_issues(s, field))
    issues.concat(escaped_char_issues(s, field))
    issues.concat(double_backslash_issues(s, field))
    issues.concat(mojibake_issues(s, field))
    issues
  end

  # TeX \'{\i} converted letter by letter: dotless i plus a combining accent
  # ("ı́") instead of the composed letter ("í").
  DOTLESS_I_COMBINING_RE = /ı([\u0300-\u036F]+)/
  # UTF-8 bytes read as Latin-1: C3/C2 lead bytes become Ã/Â before a
  # U+0080–U+00BF continuation ("Ã©" for é, "Â " for a no-break space).
  # A real Â or Ã is followed by a letter, so Portuguese text does not match.
  LATIN1_MOJIBAKE_RE = /[ÃÂ][\u0080-\u00BF]/
  REPLACEMENT_CHAR = "\uFFFD"

  def compose_dotless_i(match)
    "i#{match[1]}".unicode_normalize(:nfc)
  end

  # Returns [fixed_text, count]; only the dotless-i form is unambiguous enough
  # to repair automatically.
  def fix_dotless_i(text)
    n = 0
    fixed = text.gsub(DOTLESS_I_COMBINING_RE) do
      n += 1
      compose_dotless_i(Regexp.last_match)
    end
    [fixed, n]
  end

  def mojibake_issues(text, field)
    out = []
    text.scan(DOTLESS_I_COMBINING_RE) do
      m = Regexp.last_match
      out << "#{field}: dotless i with combining accent \"#{m[0]}\" — use \"#{compose_dotless_i(m)}\""
    end
    text.scan(LATIN1_MOJIBAKE_RE) do
      seq = Regexp.last_match(0)
      guess = seq.encode('ISO-8859-1').force_encoding('UTF-8')
      shown = guess.match?(/[[:space:]]/) ? format('U+%04X', guess.ord) : guess.inspect
      hint = guess.valid_encoding? ? " — probably #{shown}; check the PDF" : ''
      out << "#{field}: UTF-8 read as Latin-1 #{seq.inspect}#{hint}"
    end
    if text.include?(REPLACEMENT_CHAR)
      out << "#{field}: U+FFFD replacement character — the original character was lost; check the PDF"
    end
    out.uniq
  end

  def wrap_hyphen_issues(text, field)
    out = []
    PdfWrapHyphens.each_occurrence(text) do |left, right, _lineno, preview|
      detail = PdfWrapHyphens.decision_detail(left, right)
      action = case detail[:action]
               when :keep_hyphen then "keep hyphen (#{detail[:reason]})"
               when :drop_hyphen then "drop hyphen, keep space (#{detail[:reason]})"
               when :leave then "left by --fix for a corrections entry (#{detail[:reason]})"
               else "join (#{detail[:reason]})"
               end
      out << "#{field}: PDF wrap hyphen \"#{left}- #{right}\" — #{action}\n    Context: #{preview}"
    end
    out
  end

  def textbackslash_issues(text, field)
    return [] unless text.match?(TEXTBACKSLASH_RE)

    ["#{field}: \\textbackslash found — over-escaped backslash; use \\ instead (e.g. \\log not \\textbackslash{}log)"]
  end

  def ligature_issues(text, field)
    out = []
    text.each_char do |char|
      info = PDF_EXTRACTION_LIGATURES[char.ord]
      next unless info

      glyph, ascii = info
      hex = format('U+%04X', char.ord)
      out << "#{field}: PDF ligature #{glyph} (#{hex}) — replace with ASCII \"#{ascii}\""
    end
    out.uniq
  end

  def escaped_char_issues(text, field)
    out = []
    check = text.dup
    # \left\{ and \right\} are legitimate LaTeX math — strip before \$ \{ \} \_ scan
    check = check.gsub(/\\left\\{|\\right\\{/, '')
    check = check.gsub(/\\left\\}|\\right\\}/, '')
    check = strip_currency_dollars(check)
    # \{ and \} are valid literal braces; only flag them when the field shows
    # over-escaping elsewhere (see ESCAPED_BRACE_ARTIFACT_RE).
    braces_are_artifacts = brace_artifacts?(check)
    [['\\$', '\$'], ['\\{', '\{'], ['\\}', '\}'], ['\\_', '\_']].each do |pat, label|
      next if %w[\\{ \\}].include?(pat) && !braces_are_artifacts

      out << "#{field}: #{label} found — should be unescaped" if check.include?(pat)
    end
    out
  end

  # \\ is a row break inside these environments, not an artifact.
  ROW_BREAK_ENV_RE = /\\begin\{(array|matrix|[pbvBV]matrix|smallmatrix|cases|aligned|gathered|split|subarray)\}.*?\\end\{\1\}/m

  def double_backslash_issues(text, field)
    return [] unless text.gsub(ROW_BREAK_ENV_RE, '').include?('\\\\')

    ["#{field}: double backslash \\\\ found — usually a conversion artifact"]
  end

  # Control words in a BibTeX name string (author/editor/bibtex_author) that
  # cannot appear in a name. Returns [[word, suggestion_or_nil], ...] where the
  # suggestion is the braced form when the word starts with a special-letter
  # command, e.g. "lo" => "{\\l}o". Math spans ($\hat{a}$) are ignored.
  def unrecognised_name_control_words(value)
    text = value.to_s.gsub(/(?<!\\)\$[^$]*\$/, '')
    text.scan(/(?<!\\)\\([A-Za-z]+)/).flatten.uniq.reject { |w| NAME_CONTROL_WORDS.include?(w) }.map do |word|
      prefix = NAME_LETTER_COMMANDS.select { |c| word.start_with?(c) }.max_by(&:length)
      [word, prefix ? "{\\#{prefix}}#{word[prefix.length..]}" : nil]
    end
  end
end
