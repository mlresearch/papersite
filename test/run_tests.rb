#!/usr/bin/env ruby

require 'test/unit'
require_relative 'test_bibtex_cleaner'
require_relative 'test_bibtex_keys'
require_relative 'test_tidy_bib_unicode'
require_relative 'test_fill_bibtex_author'
require_relative 'test_abstract_paragraphs'
require_relative 'test_restore_abstract_paragraphs'
require_relative 'test_restore_abstract_braces'
require_relative 'test_abstract_grouping_braces'

# Run the test suite
Test::Unit::AutoRunner.run
