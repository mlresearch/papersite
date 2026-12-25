#!/usr/bin/env ruby
# frozen_string_literal: true

require 'test/unit'
require 'bibtex'
require 'yaml'
require 'date'
require 'tmpdir'
require 'fileutils'
require 'open3'
require_relative '../lib/mlresearch'

class TestAbstractParagraphs < Test::Unit::TestCase
  CHECK_POSTS = File.expand_path('../lib/check_posts.rb', __dir__)

  def test_fold_paragraphs_wraps_and_blank_lines
    raw = "\n  First paragraph\n  line two.\n\n  Second paragraph\n\n\n  Third paragraph.  \n"
    assert_equal(
      "First paragraph line two.\n\nSecond paragraph\n\nThird paragraph.",
      MLResearch.fold_paragraphs(raw)
    )
  end

  def test_fold_paragraphs_handles_par_without_matching_partial
    raw = "Compute $\\partial f / \\partial x$.\\par Next paragraph.\\par{} Final \\\\par line."
    assert_equal(
      "Compute $\\partial f / \\partial x$.\n\nNext paragraph.\n\nFinal \\\\par line.",
      MLResearch.fold_paragraphs(raw)
    )
  end

  def test_fold_paragraphs_normalizes_crlf
    raw = "Line one\r\n  line two.\r\n\r\nSecond\r\n  paragraph."
    folded = MLResearch.fold_paragraphs(raw)
    assert_equal("Line one line two.\n\nSecond paragraph.", folded)
    assert_false(folded.include?("\r"))
  end

  def test_bibtohash_preserves_paragraphs_and_folds_other_fields
    bib_src = <<~BIB
      @InProceedings{no26a,
        title = {A Multi-line
          {Bayes} Title},
        author = {{The
          Consortium} and No,
          True},
        pages = {1--10},
        note = {First note
          wrapped.

          Second note.},
        abstract = {End with {braced $x_1$}.

          We study Caf\\'e---and $\\partial y$
          across lines.}
      }
    BIB
    bib = BibTeX.parse(bib_src.gsub(/\r\n?/, "\n"), strip: false)
    ha = MLResearch.bibtohash(bib[:no26a])

    assert_equal('A Multi-line Bayes Title', ha['title'])
    assert_equal('A Multi-line {Bayes} Title', ha['tex_title'])
    assert_equal('1-10', ha['page'])
    assert_equal(
      [{ 'given' => '', 'family' => 'The Consortium' }, { 'given' => 'True', 'family' => 'No' }],
      ha['author']
    )
    assert_equal('{The Consortium} and No, True', ha['bibtex_author'])
    assert_equal("First note wrapped.\n\nSecond note.", ha['note'])
    assert_equal(
      "End with {braced $x_1$}.\n\nWe study Café—and $\\partial y$ across lines.",
      ha['abstract']
    )
  end

  def test_whitespace_only_abstract_is_dropped
    bib = BibTeX.parse("@InProceedings{empty26a, title={T}, author={Doe, Jane}, abstract={\n   \n}}", strip: false)
    ha = MLResearch.bibtohash(bib[:empty26a])
    assert_false(ha.key?('abstract'))
  end

  def test_generated_post_yaml_passes_check_posts
    bib = BibTeX.parse(<<~BIB, strip: false)
      @InProceedings{no26a,
        title = {Testing Paragraphs},
        author = {No, True},
        pages = {1-5},
        abstract = {First paragraph with $x_1 + x_2$.

          Second paragraph.}
      }
    BIB
    ha = MLResearch.bibtohash(bib[:no26a])
    ha['pdf'] = 'https://raw.githubusercontent.com/mlresearch/v999/main/assets/no26a/no26a.pdf'

    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, '_posts'))
      post_path = File.join(dir, '_posts', '2026-12-25-no26a.md')
      File.open(post_path, 'w') do |out|
        out.puts ha.to_yaml(ExplicitTypes: true)
        out.puts '---'
      end

      loaded = YAML.safe_load(File.read(post_path).split(/^---\s*$/)[1], permitted_classes: [Date, Time, Symbol])
      assert_equal("First paragraph with $x_1 + x_2$.\n\nSecond paragraph.", loaded['abstract'])

      stdout, stderr, status = Open3.capture3('ruby', CHECK_POSTS, '-d', dir)
      assert(status.success?, "check_posts failed:\n#{stdout}\n#{stderr}")
    end
  end
end
