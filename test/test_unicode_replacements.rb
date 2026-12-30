#!/usr/bin/env ruby

require 'test/unit'
require 'open3'
require 'tmpdir'
require_relative '../lib/unicode_replacements'

class TestUnicodeReplacements < Test::Unit::TestCase
  TIDY = File.expand_path('../lib/tidy_bib_unicode.rb', __dir__)
  FIXTURE = File.expand_path('../tests/fixtures/unmapped_unicode/proceedings.bib', __dir__)

  def test_unmapped_lists_each_missing_character_once
    assert_equal %w[ꙮ 𐎀], UnicodeReplacements.unmapped('é ꙮ 𐎀 ꙮ', { 'é' => "\\'{e}" })
  end

  def test_combining_marks_are_never_mapped
    assert_equal ["\u0301"], UnicodeReplacements.unmapped("e\u0301", { "\u0301" => "\\'" })
    assert_empty UnicodeReplacements.load.keys.grep(/\p{M}/)
  end

  def test_strict_tidy_names_every_missing_character
    Dir.mktmpdir do |dir|
      output = File.join(dir, 'out.bib')
      out, status = Open3.capture2e('ruby', TIDY, FIXTURE, output, '--accept-all', '--strict', '--quiet')
      assert_equal 2, status.exitstatus
      assert_match(/U\+A66E/, out)
      assert_match(/U\+10380/, out)
      assert !File.exist?(output)
    end
  end
end
