#!/usr/bin/env ruby

require 'test/unit'
require 'tmpdir'
require 'open3'

class TestTidyBibUnicode < Test::Unit::TestCase
  TIDY = File.expand_path('../lib/tidy_bib_unicode.rb', __dir__)

  def tidy(abstract)
    Dir.mktmpdir do |dir|
      input = File.join(dir, 'in.bib')
      output = File.join(dir, 'out.bib')
      File.write(input, "@InProceedings{doe26a,\n  abstract = {#{abstract}}\n}\n", encoding: 'UTF-8')
      _out, status = Open3.capture2e('ruby', TIDY, input, output, '--accept-all', '--strict', '--quiet')
      assert status.success?, "tidy_bib_unicode failed in strict mode for #{abstract.inspect}"
      File.read(output, encoding: 'UTF-8')
    end
  end

  # v358 ksouri26a: "Top-𝐾 set F1" with math-italic letters pasted from the PDF.
  def test_math_italic_letters_become_math_mode
    out = tidy("Top-\u{1D43E} set F1 over \u{1D45B} datasets")
    assert_include out, 'Top-$K$ set F1 over $n$ datasets'
  end

  # v358 rogers26a: "reported in §4".
  def test_section_sign_becomes_latex_command
    out = tidy("reported in \u00A74.")
    assert_include out, 'reported in {\S}4.'
  end
end
