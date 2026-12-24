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

class TestMojibake < Minitest::Test
  def test_dotless_i_with_combining_accent_is_flagged
    issues = TextFieldArtifacts.mojibake_issues("Martı\u0301nek and Waı\u0308ss", 'family')
    assert_equal 2, issues.size
    assert_match(/use "í"/, issues[0])
    assert_match(/use "ï"/, issues[1])
  end

  def test_latin1_misread_is_flagged_with_guess
    issues = TextFieldArtifacts.mojibake_issues("Ren\u00C3\u00A9 and track\u00C2\u00A01", 'abstract')
    assert_equal 2, issues.size
    assert_match(/probably "é"/, issues[0])
  end

  def test_replacement_character_is_flagged
    refute_empty TextFieldArtifacts.mojibake_issues("the model\uFFFDs output", 'abstract')
  end

  def test_portuguese_capitals_and_turkish_dotless_i_pass
    text = 'SÃO PAULO, ÂNGELO and Âmbito; Işık Kırca'
    assert_empty TextFieldArtifacts.mojibake_issues(text, 'abstract')
  end

  def test_fix_dotless_i_composes_nfc_letters
    fixed, n = TextFieldArtifacts.fix_dotless_i("Jiřı\u0301 Martı\u0301nek, Waı\u0308ss, Işık")
    assert_equal 3, n
    assert_equal 'Jiří Martínek, Waïss, Işık', fixed
    assert fixed.unicode_normalized?(:nfc)
  end
end
