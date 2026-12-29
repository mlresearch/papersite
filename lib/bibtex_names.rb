# Structure checks for BibTeX name lists (author / editor fields).
#
# BibTeX allows at most two commas in a name: "von Last, First" or
# "von Last, Jr, First". When " and " is replaced by a comma, two people run
# together. With three or more commas bibtex-ruby returns an empty list, so the
# whole paper used to disappear from the volume; with two, the second author's
# name is published as part of the first.

module BibTeXNames
  # Middle part of "von Last, Jr, First". Roman numerals must be upper case:
  # "Xi" and "Vi" are given names.
  SUFFIX_RE = /\A(?:(?i:jr|jnr|sr|snr|\d+(?:st|nd|rd|th))\.?|I{1,3}|IV|VI{0,3}|IX|X)\z/

  module_function

  # Split a name list on " and " outside braces, as BibTeX does, so
  # "{Research and Development Group}" stays one name.
  def split_names(value)
    split_top_level(value.gsub(/\s+/, ' '), /\s+and\s+/i)
  end

  # Split one name on its commas outside braces, keeping empty parts.
  def name_parts(name)
    split_top_level(name, /,/)
  end

  # Returns a description of the problem, or nil when the commas are valid.
  # "Name,," is the documented form for a single name.
  def comma_problem(name)
    parts = name_parts(name)
    commas = parts.size - 1
    return nil if commas < 2
    return "#{commas} commas in one name" if commas > 2

    _last, middle, first = parts
    return nil if middle.empty?
    return nil if !first.empty? && middle.delete('{}').strip.match?(SUFFIX_RE)

    '2 commas in one name'
  end

  def split_top_level(text, separator)
    parts = [+'']
    depth = 0
    text.scan(/\\.|[{}]|#{separator}|./m) do |token|
      case token
      when '{' then depth += 1
      when '}' then depth -= 1
      end
      if depth <= 0 && token.match?(/\A#{separator}\z/)
        parts << +''
      else
        parts.last << token
      end
    end
    parts.map(&:strip)
  end
end
