#!/usr/bin/env ruby
# frozen_string_literal: true

require 'test/unit'
require_relative '../lib/abstract_grouping_braces'
require_relative '../lib/mlresearch'

Symbol.send(:remove_method, :call) if Symbol.method_defined?(:call)

class TestAbstractGroupingBraces < Test::Unit::TestCase
  G = AbstractGroupingBraces

  def test_unwraps_decoded_accent_groups
    assert_equal 'Kreĭn spaces', G.unwrap('Kre{ĭ}n spaces')
    assert_equal 'Poincaré inequality', G.unwrap('Poincar{é} inequality')
    assert_equal 'Nyström method', G.unwrap('Nystr{ö}m method')
    assert_equal 'Candès', G.unwrap('Cand{è}s')
  end

  def test_composes_dotless_i_then_unwraps
    assert_equal 'Kreĭn spaces', G.unwrap("Kre{ı\u0306}n spaces")
  end

  def test_preserves_math_braces
    assert_equal 'Let $x^{2}$ be', G.unwrap('Let $x^{2}$ be')
    assert_equal 'over $\mathbb{R}^{d}$', G.unwrap('over $\mathbb{R}^{d}$')
    assert_equal 'display \[x^{2}\] end', G.unwrap('display \[x^{2}\] end')
  end

  def test_preserves_escaped_braces
    assert_equal 'literal \{brace\}', G.unwrap('literal \{brace\}')
    assert_equal 'set $\{0, 1\}$', G.unwrap('set $\{0, 1\}$')
  end

  def test_preserves_markup_command_braces
    assert_equal '\emph{high} probability', G.unwrap('\emph{high} probability')
    assert_equal '{\em high} probability', G.unwrap('{\em high} probability')
    assert_equal '\textit{method name}', G.unwrap('\textit{method name}')
    assert_equal '\begin{itemize}\item one\end{itemize}',
                 G.unwrap('\begin{itemize}\item one\end{itemize}')
  end

  def test_leaves_ascii_capitalisation_groups
    assert_equal '{K}rein', G.unwrap('{K}rein')
  end

  def test_leaves_sets_scripts_dashes_and_abbreviations
    assert_equal 'hypercube {0,1}^n', G.unwrap('hypercube {0,1}^n')
    assert_equal 'rate n^{2} and d_{th}', G.unwrap('rate n^{2} and d_{th}')
    assert_equal 'bias {—} e.g.', G.unwrap('bias {—} e.g.')
    assert_equal 'models ({LLM}s)', G.unwrap('models ({LLM}s)')
    assert_equal '\emph{a} prior', G.unwrap('\emph{a} prior')
    assert_equal 'O(1/SQRT{T})', G.unwrap('O(1/SQRT{T})')
    assert_equal '\emph{linear $k$-junta}', G.unwrap('\emph{linear $k$-junta}')
    assert_equal '{\em independent of $d$}', G.unwrap('{\em independent of $d$}')
    assert_equal 'up to $\\sim$2$\\times$ faster', G.unwrap('up to $\\sim$2$\\times$ faster')
  end

  def test_leftover_detects_grouping_and_passes_clean_text
    assert G.leftover?('Kre{ĭ}n')
    assert G.leftover?('Poincar{é}')
    refute G.leftover?('Poincaré')
    refute G.leftover?('Let $x^{2}$ be')
    refute G.leftover?('\emph{high} probability')
    refute G.leftover?('literal \{brace\}')
  end

  def test_math_spans_stay_byte_identical
    before = 'Poincar{é} bound $x^{2}$ and \[y_{i}\]'
    after = G.unwrap(before)
    assert_equal 'Poincaré bound $x^{2}$ and \[y_{i}\]', after
    assert G.math_unchanged?(before, after)
  end
end

class TestDetexAbstractGroupingBraces < Test::Unit::TestCase
  def test_detex_abstract_unwraps_named_accents
    assert_equal 'Kreĭn spaces', MLResearch.detex_abstract('Kre{\u{\i}}n spaces')
    assert_equal 'Poincaré inequality', MLResearch.detex_abstract("Poincar{\\'e} inequality")
    assert_equal 'Nyström method', MLResearch.detex_abstract('Nystr{\"o}m method')
    assert_equal 'Candès', MLResearch.detex_abstract('Cand{\`e}s')
  end

  def test_detex_abstract_keeps_math_and_markup
    assert_equal 'Let $x^{2}$ be', MLResearch.detex_abstract('Let $x^{2}$ be')
    assert_equal 'literal \{brace\}', MLResearch.detex_abstract('literal \{brace\}')
    assert_equal '\emph{high} probability', MLResearch.detex_abstract('\emph{high} probability')
  end

  def test_published_form_matches_detex_abstract_on_ascii
    raw = "Poincar{\\'e} and Kre{\\u{\\i}}n with $x^{2}$ and \\emph{high}."
    assert_equal MLResearch.detex_abstract(raw.dup), AbstractGroupingBraces.published_form(raw)
  end
end
