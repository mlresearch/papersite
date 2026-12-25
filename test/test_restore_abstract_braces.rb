#!/usr/bin/env ruby
# frozen_string_literal: true

require 'test/unit'
require 'tmpdir'
require 'fileutils'
require_relative '../lib/restore_abstract_braces'

# facets' Symbol#call makes test-unit treat assertion failures as handled, so
# failing tests report "0 failures" and only the pass percentage drops.
Symbol.send(:remove_method, :call) if Symbol.method_defined?(:call)

class TestRestoreAbstractBraces < Test::Unit::TestCase
  B = AbstractBraceRestorer

  SAMPLE_BIB = <<~'BIB'
    @InProceedings{damaged17,
      title = {Unedited Damage},
      author = {Doe, Jane},
      pages = {1--10},
      abstract = {We achieve a rate of $(2k)^{-1}$ over $\mathbb{R}^d$ with \emph{high} probability.}
    }

    @InProceedings{edited17,
      title = {Edited On The Path},
      author = {Roe, Rick},
      pages = {11--20},
      abstract = {The bound is $\sqrt{kT}$ and the loss is $O(n^{1/2})$ in expectation.}
    }

    @InProceedings{divergent17,
      title = {Divergent Edit},
      author = {Poe, Pat},
      pages = {21--30},
      abstract = {Regret of $\sqrt{L_\star K \ln N}$ is optimal.}
    }

    @InProceedings{plain17,
      title = {No Braces},
      author = {Low, Lee},
      pages = {31--40},
      abstract = {A plain abstract with no markup at all.}
    }
  BIB

  def legacy(key)
    B.legacy_2017(entry(key).raw_abstract)
  end

  def entry(key)
    B.parse_entries(SAMPLE_BIB).find { |e| e.key == key }
  end

  def test_legacy_model_strips_braces_and_decodes_symbols
    assert_equal 'We achieve a rate of $(2k)^-1$ over $\mathbbR^d$ with \emphhigh probability.',
                 legacy('damaged17')
    assert_equal 'Regret of $\sqrtL_⋆K \ln N$ is optimal.', legacy('divergent17')
  end

  def test_modern_keeps_braces
    assert_includes B.modern(entry('damaged17').raw_abstract), '$(2k)^{-1}$'
  end

  def test_parse_entries_reads_first_page
    assert_equal %w[1 11 21 31], B.parse_entries(SAMPLE_BIB).map(&:firstpage)
  end

  def test_edit_distance
    assert_equal 0, B.edit_distance('abc', 'abc')
    assert_equal 2, B.edit_distance('abc', 'abd')
    assert_equal 3, B.edit_distance('', 'abc')
    assert_equal 4, B.lcs_length('abcd', 'xaybzcwd')
    assert_equal 4, B.lcs_length('xaybzcwd', 'abcd')
  end

  def test_on_edit_path
    leg = '$\sqrtkT$'
    mod = '$\sqrt{kT}$'
    assert B.on_edit_path?(leg, '$\sqrt{kT$', mod)
    assert B.on_edit_path?(leg, leg, mod)
    assert !B.on_edit_path?(leg, '$\sqrt{k}T$', mod)
  end

  def test_html_conversion_protects_math
    html, left = B.text_markup_to_html('An \emph{exact} rate $\textbf{x}^{2}$ for {\bf all} \textsc{Algo}\/.')
    assert_equal 'An <em>exact</em> rate $\textbf{x}^{2}$ for <strong>all</strong> ' \
                 '<span style="font-variant: small-caps;">Algo</span>.', html
    assert_empty left
  end

  def test_html_conversion_underline
    html, left = B.text_markup_to_html('FASJEM for \underline{fa}st and \underline{s}calable.')
    assert_equal 'FASJEM for <u>fa</u>st and <u>s</u>calable.', html
    assert_empty left
  end

  def test_html_conversion_removes_text_mode_braces_only
    html, left = B.text_markup_to_html('Lov{á}sz showed \[x^{2}\]{samples} suffice, costing \{1\}.')
    assert_equal 'Lovász showed \[x^{2}\]samples suffice, costing \{1\}.', html
    assert_empty left
  end

  def test_html_conversion_lists
    html, = B.text_markup_to_html("We show:\n\\begin{itemize}\n\\item one\n\\item two\n\\end{itemize}\nDone.")
    assert_equal 'We show: <ul><li>one</li><li>two</li></ul> Done.', html
    html, = B.text_markup_to_html('\begin{enumerate} \item [(a)] first \item [(b)] second \end{enumerate}')
    assert_equal '<ol style="list-style-type: none;"><li>(a) first</li><li>(b) second</li></ol>', html
  end

  def test_html_conversion_reports_leftover_commands
    _, left = B.text_markup_to_html('See \cite{x} and $\alpha$.')
    assert_equal ['\cite'], left
  end

  def test_apply_macros
    assert_equal 'For $x \in \mathbb{R}$ and $y$', B.apply_macros('For $\x{} \in \R$ and $y$',
                                                                  { 'x' => 'x', 'R' => '\mathbb{R}' })
    assert_equal '$\Rho$', B.apply_macros('$\Rho$', { 'R' => '\mathbb{R}' })
  end

  def post(id, page, abstract, title)
    ["_posts/2017-01-01-#{id}.md", { 'id' => id, 'firstpage' => page, 'title' => title, 'abstract' => abstract }]
  end

  def test_match_posts_by_page_then_title
    entries = B.parse_entries(SAMPLE_BIB)
    posts = [post('a', 11, '', 'Edited On The Path'), post('b', 99, '', 'No Braces'), post('c', 98, '', 'Unknown')]
    matched = B.match_posts(entries, posts)
    assert_equal 'edited17', matched['_posts/2017-01-01-a.md'].key
    assert_equal 'plain17', matched['_posts/2017-01-01-b.md'].key
    assert_nil matched['_posts/2017-01-01-c.md']
  end

  def classify(key, current, first: nil, accept: false, macros: nil)
    path, fm = post(key, 1, current, 'T')
    B.classify(entry(key), first || legacy(key), path, fm, accept: accept, macros: macros)
  end

  def test_classify_unedited
    r = classify('damaged17', legacy('damaged17'))
    assert_equal :unedited, r.classification
    assert_equal 'We achieve a rate of $(2k)^{-1}$ over $\mathbb{R}^d$ with <em>high</em> probability.',
                 r.new_abstract
  end

  def test_classify_unaffected_after_restoration
    target = classify('damaged17', legacy('damaged17')).new_abstract
    assert_equal :unaffected, classify('damaged17', target).classification
    assert_equal :unaffected, classify('plain17', legacy('plain17')).classification
  end

  def test_classify_markup_only
    r = classify('damaged17', B.modern(entry('damaged17').raw_abstract))
    assert_equal :markup, r.classification
    assert_includes r.new_abstract, '<em>high</em>'
  end

  def test_classify_on_path
    partial = legacy('edited17').sub('\sqrtkT', '\sqrt{kT}')
    assert_equal :on_path, classify('edited17', partial).classification
  end

  def test_classify_divergent_needs_accept
    hand = 'Regret of $\sqrt{L_⋆}K \ln N$ is optimal.'
    r = classify('divergent17', hand)
    assert_equal :divergent, r.classification
    assert_nil r.new_abstract
    r = classify('divergent17', hand, accept: true)
    assert_equal 'Regret of $\sqrt{L_\star K \ln N}$ is optimal.', r.new_abstract
  end

  def test_classify_model_mismatch
    r = classify('damaged17', legacy('damaged17'), first: 'Something else entirely.')
    assert_equal :model_mismatch, r.classification
    assert !B.gate_passes?([r])
  end

  def test_classify_blocked_on_leftover_command
    bib = SAMPLE_BIB.sub('with \emph{high} probability', 'as in \cite{x}')
    e = B.parse_entries(bib).find { |x| x.key == 'damaged17' }
    path, fm = post('damaged17', 1, B.legacy_2017(e.raw_abstract), 'T')
    r = B.classify(e, B.legacy_2017(e.raw_abstract), path, fm)
    assert_equal :blocked, r.classification
    assert_match(/\\cite/, r.note)
  end

  def write_post(dir, id, page, title, abstract)
    path = File.join(dir, '_posts', "2017-01-01-#{id}.md")
    fm = { 'title' => title, 'abstract' => abstract, 'layout' => 'inproceedings',
           'id' => id, 'firstpage' => page }
    File.write(path, "#{fm.to_yaml}---\n")
  end

  def git(dir, *args)
    system('git', '-C', dir, *args, out: File::NULL, err: File::NULL) || raise("git #{args.join(' ')}")
  end

  def make_volume(dir, first_abstracts)
    FileUtils.mkdir_p(File.join(dir, '_posts'))
    git(dir, 'init', '-q')
    git(dir, 'config', 'user.email', 't@example.com')
    git(dir, 'config', 'user.name', 'T')
    File.write(File.join(dir, 'vol17.bib'), SAMPLE_BIB)
    first_abstracts.each { |id, (page, title, abs)| write_post(dir, id, page, title, abs) }
    git(dir, 'add', '-A')
    git(dir, 'commit', '-q', '-m', 'publish')
  end

  def capture
    status = nil
    out, err = capture_output { status = yield }
    [status, out, err]
  end

  def volume_posts
    {
      'doe17a' => [1, 'Unedited Damage', legacy('damaged17')],
      'roe17a' => [11, 'Edited On The Path', legacy('edited17')],
      'poe17a' => [21, 'Divergent Edit', legacy('divergent17')],
      'low17a' => [31, 'No Braces', legacy('plain17')]
    }
  end

  def test_run_volume_fix_with_gate_and_accept
    Dir.mktmpdir do |dir|
      make_volume(dir, volume_posts)
      write_post(dir, 'roe17a', 11, 'Edited On The Path', legacy('edited17').sub('\sqrtkT', '\sqrt{kT}'))
      write_post(dir, 'poe17a', 21, 'Divergent Edit', 'Regret of $\sqrt{L_⋆}K \ln N$ is optimal.')
      git(dir, 'commit', '-q', '-am', 'hand edits')

      status, out, err = capture { B.run_volume(dir) }
      assert_equal 0, status
      assert_match(/unaffected=1 markup=0 unedited=1 on_path=1 divergent=1/, out)
      assert_match(/REVIEW .*poe17a/, err)

      status, out, = capture { B.run_volume(dir, fix: true, accept: ['poe17a']) }
      assert_equal 0, status
      assert_match(/wrote 3 post/, out)
      fm = AbstractParagraphRestorer.load_frontmatter(File.read(File.join(dir, '_posts', '2017-01-01-poe17a.md')))
      assert_equal 'Regret of $\sqrt{L_\star K \ln N}$ is optimal.', fm['abstract']
      assert_equal 21, fm['firstpage']

      _, out, = capture { B.run_volume(dir) }
      assert_match(/unaffected=4 markup=0 unedited=0 on_path=0 divergent=0/, out)
    end
  end

  def test_run_volume_refuses_when_gate_fails
    Dir.mktmpdir do |dir|
      posts = volume_posts
      posts['doe17a'] = [1, 'Unedited Damage', 'A different first-published abstract.']
      make_volume(dir, posts)
      before = File.read(File.join(dir, '_posts', '2017-01-01-roe17a.md'))
      status, _, err = capture { B.run_volume(dir, fix: true) }
      assert_equal 1, status
      assert_match(/gate failed/, err)
      assert_equal before, File.read(File.join(dir, '_posts', '2017-01-01-roe17a.md'))
    end
  end
end
