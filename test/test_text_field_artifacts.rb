# frozen_string_literal: true

require 'minitest/autorun'
require_relative '../lib/text_field_artifacts'

class TestDoubleBackslash < Minitest::Test
  def test_row_break_in_array_is_not_flagged
    text = '$\left(\begin{array}{c}N \\\\{k}\end{array}\right)$ time'
    assert_empty TextFieldArtifacts.double_backslash_issues(text, 'abstract')
  end

  def test_over_escaped_command_is_flagged
    text = 'assuming $\\\\mathsf{P} \\\\neq \\\\mathsf{NP}$'
    refute_empty TextFieldArtifacts.double_backslash_issues(text, 'abstract')
  end

  def test_double_backslash_outside_array_is_flagged
    text = '$\begin{array}{c}a\\\\b\end{array}$ then.\\\\{We} revisit'
    refute_empty TextFieldArtifacts.double_backslash_issues(text, 'abstract')
  end
end
