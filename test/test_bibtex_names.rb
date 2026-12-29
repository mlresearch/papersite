#!/usr/bin/env ruby

require 'test/unit'
require_relative '../lib/bibtex_names'

class TestBibTeXNames < Test::Unit::TestCase
  def test_valid_forms
    ['Hertz, Alain', 'von Last, Jr, First', 'Clancy, Jr., David', "Daum\\'e, III, Hal",
     'Matsen, IV, Frederick A.', 'Smith, {Jr.}, John', 'Mausam,,', 'Smith,, John',
     '{Research, Development, and Policy Group}', 'YanjunXu'].each do |name|
      assert_nil BibTeXNames.comma_problem(name), name
    end
  end

  def test_missing_and
    assert_equal '3 commas in one name', BibTeXNames.comma_problem('Perreault, Vincent, Labib, Richard')
    ['Hertz, Alain, Labib', 'Wang, Xi, Li', 'Nguyen, Vi, Tran', 'Dalchau, Neil,',
     'King, Martin, Jr.', 'Clancy, Jr.,'].each do |name|
      assert_equal '2 commas in one name', BibTeXNames.comma_problem(name), name
    end
  end

  def test_split_names_ignores_and_inside_braces
    assert_equal ['{Research and Development}', 'Doe, Jane', 'Anderson, Andy'],
                 BibTeXNames.split_names("{Research and Development} and Doe, Jane\n  AND Anderson, Andy")
  end
end
