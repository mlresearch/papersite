#!/usr/bin/env ruby
# frozen_string_literal: true

require 'test/unit'
require 'tmpdir'
require 'fileutils'
require_relative '../lib/restore_abstract_paragraphs'

class TestRestoreAbstractParagraphs < Test::Unit::TestCase
  SAMPLE_BIB = <<~BIB
    @InProceedings{casea26a,
      title = {Unedited Paper},
      author = {No, True},
      pages = {1--10},
      abstract = {First paragraph wraps across
        two lines cleanly with $x_1 + x_2$.

        Second paragraph explains the empirical evaluation.}
    }

    @InProceedings{casec26a,
      title = {Post Edited Paper},
      author = {Doe, Jane},
      pages = {11--20},
      abstract = {We introduce a fast solver for convex problems with strong guarantees.

        Experiments on three benchmarks confirm quadratic convergence.}
    }

    @InProceedings{cased26a,
      title = {Boundary Rewritten Paper},
      author = {Smith, Alex},
      pages = {21--30},
      abstract = {Original ending right at boundary.

        Original opening right after boundary.}
    }

    @InProceedings{single26a,
      title = {Single Paragraph Paper},
      author = {Roe, Sam},
      pages = {31--40},
      abstract = {Only one paragraph
        wrapped across two lines.}
    }
  BIB

  def test_extract_candidates_picks_only_multi_paragraph_entries
    cands = AbstractParagraphRestorer.extract_candidates(SAMPLE_BIB)
    assert_equal(%w[casea26a casec26a cased26a], cands.map(&:bib_key))
    assert_equal(
      "First paragraph wraps across two lines cleanly with $x_1 + x_2$.\n\n" \
      'Second paragraph explains the empirical evaluation.',
      cands.first.restored
    )
  end

  def test_classifications_and_surgical_rewrite
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, '_posts'))
      bib_path = File.join(dir, 'vol.bib')
      File.write(bib_path, SAMPLE_BIB)

      # Case A: exact legacy flattened abstract, plus extra custom keys we must preserve
      post_a = File.join(dir, '_posts', '2026-12-25-casea26a.md')
      File.write(post_a, <<~MD)
        ---
        title: Unedited Paper
        custom_note: keep-me
        abstract: First paragraph wraps across two lines cleanly with $x_1 + x_2$. Second
          paragraph explains the empirical evaluation.
        id: casea26a
        author:
        - given: 'True'
          family: 'No'
        ---
        Body text preserved.
      MD

      # Case C: editor fixed a word inside paragraph 1 on gh-pages ("fast" -> "provably fast"),
      # leaving the paragraph join anchors intact
      post_c = File.join(dir, '_posts', '2026-12-25-casec26a.md')
      File.write(post_c, <<~MD)
        ---
        title: Post Edited Paper
        abstract: We introduce a provably fast solver for convex problems with strong guarantees. Experiments on three benchmarks confirm quadratic convergence.
        id: casec26a
        author:
        - given: Jane
          family: Doe
        ---
      MD

      # Case D: editor rewrote across the paragraph join — must NOT be modified
      post_d = File.join(dir, '_posts', '2026-12-25-cased26a.md')
      original_d = <<~MD
        ---
        title: Boundary Rewritten Paper
        abstract: Completely rewritten transition sentence here.
        id: cased26a
        author:
        - given: Alex
          family: Smith
        ---
      MD
      File.write(post_d, original_d)

      rc = AbstractParagraphRestorer.run_volume(dir, bib_file: bib_path, fix: true)
      assert_equal(0, rc)

      fm_a = AbstractParagraphRestorer.load_frontmatter(File.read(post_a))
      assert_equal('keep-me', fm_a['custom_note'])
      assert_equal({ 'given' => 'True', 'family' => 'No' }, fm_a['author'].first)
      assert_equal(
        "First paragraph wraps across two lines cleanly with $x_1 + x_2$.\n\n" \
        'Second paragraph explains the empirical evaluation.',
        fm_a['abstract']
      )
      assert(File.read(post_a).end_with?("Body text preserved.\n"))

      fm_c = AbstractParagraphRestorer.load_frontmatter(File.read(post_c))
      assert_equal(
        "We introduce a provably fast solver for convex problems with strong guarantees.\n\n" \
        'Experiments on three benchmarks confirm quadratic convergence.',
        fm_c['abstract']
      )

      assert_equal(original_d, File.read(post_d))
    end
  end
end
