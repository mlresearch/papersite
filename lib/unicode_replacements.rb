# Lookup of unicode_replacements.yml, shared by check_volume.rb (lint) and
# tidy_bib_unicode.rb (build), so that lint reports what the build would refuse.

require 'yaml'

module UnicodeReplacements
  PATH = File.expand_path('../unicode_replacements.yml', __dir__)
  NON_ASCII_RE = /[^\u0000-\u007F]/

  module_function

  def load(path = PATH)
    return {} unless File.exist?(path)

    YAML.load_file(path) || {}
  end

  # Characters in +text+ that cannot be converted, in order of appearance: those
  # with no entry in +replacements+, and combining marks whatever the entry.
  def unmapped(text, replacements = load)
    text.scan(NON_ASCII_RE).uniq.reject { |char| replacements.key?(char) && !combining?(char) }
  end

  # A combining mark modifies the character before it, but a replacement only
  # sees the mark: "e" + U+0301 became "e\\'", accenting the next letter.
  def combining?(char)
    char.match?(/\p{M}/)
  end

  # "'≡' (U+2261 IDENTICAL TO)". The name needs the unicode-name gem, which
  # pmlint does not install for volume editors. Combining characters get a
  # dotted circle so that they do not attach to the quotation mark.
  def describe(char)
    shown = combining?(char) ? "\u25CC#{char}" : char
    ["'#{shown}' (#{format('U+%04X', char.ord)}", name(char)].compact.join(' ') + ')'
  end

  def name(char)
    require 'unicode/name'
    Unicode::Name.of(char)
  rescue LoadError
    nil
  end
end
