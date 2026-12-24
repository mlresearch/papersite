#!/usr/bin/env ruby
# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../lib/wrap_hyphen_review'

class TestWrapHyphenReview < Minitest::Test
  TEXT = <<~YAML
    ---
    title: A Fixture
    abstract: We study the projec- tion of a ma- trix for Karhu- nen and
      large- scale data with $x_1$- norm terms and noisily- annotated sets, in
      both intra- and inter-cluster settings, using ap-
      proximations.
    ---
  YAML

  def rows
    @rows ||= WrapHyphenReview.rows_for(TEXT.dup)
  end

  def row(before)
    rows.find { |r| r[:before] == before } || flunk("no row for #{before}")
  end

  def test_rows_reproduce_fix
    replayed = TEXT.dup
    rows.each { |r| replayed = replayed.sub(/#{Regexp.escape(r[:before]).sub('\\ ', '\s+')}/, r[:after]) }
    assert_equal PdfWrapHyphens.fix(TEXT.dup)[0], replayed
  end

  def test_confident_joins_are_not_doubtful
    refute row('projec- tion')[:doubtful]
    refute row('ma- trix')[:doubtful]
    assert_equal 'projection', row('projec- tion')[:after]
  end

  def test_guesses_and_capitals_are_doubtful
    assert row('Karhu- nen')[:doubtful]
  end

  def test_two_word_compound_kept
    r = row('noisily- annotated')
    assert_equal 'keep_hyphen', r[:action]
    assert_equal 'noisily-annotated', r[:after]
  end

  def test_suspended_prefix_not_listed
    assert_nil(rows.find { |r| r[:before].start_with?('intra-') })
  end

  def test_cross_line_wrap_listed_with_flat_context
    r = row('ap- proximations')
    assert_equal 'approximations', r[:after]
    refute_includes r[:context], "\n"
  end
end
