#!/usr/bin/env ruby

require 'test/unit'
require 'tmpdir'
require 'open3'
require 'fileutils'

class TestFillBibtexAuthor < Test::Unit::TestCase
  FILL = File.expand_path('../lib/fill_bibtex_author.rb', __dir__)
  CHECK_POSTS = File.expand_path('../lib/check_posts.rb', __dir__)

  POST = <<~MD
    ---
    title: Example
    abstract: An abstract.
    layout: inproceedings
    id: goix15
    author:
    - given: Stéphan
      family: Clémençon
    - given: Piotr
      family: Miłoś
    - given: Jane
      family: O’Neil
    pdf: https://example.com/goix15.pdf
    ---
  MD

  def with_volume(post = POST)
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, '_posts'))
      path = File.join(dir, '_posts', '2015-06-26-goix15.md')
      File.write(path, post, encoding: 'UTF-8')
      yield dir, path
    end
  end

  def fill(dir, *args)
    Open3.capture2e('ruby', FILL, '-d', dir, *args)
  end

  def test_check_mode_reports_and_does_not_write
    with_volume do |dir, path|
      out, status = fill(dir)
      assert_equal 1, status.exitstatus, out
      assert_include out, 'goix15'
      assert_equal POST, File.read(path, encoding: 'UTF-8')
    end
  end

  def test_fix_inserts_braced_bibtex_author_before_author
    with_volume do |dir, path|
      out, status = fill(dir, '--fix')
      assert status.success?, out
      text = File.read(path, encoding: 'UTF-8')
      assert_include text,
                     "bibtex_author: Cl{\\'{e}}men{\\c{c}}on, St{\\'{e}}phan and " \
                     "Mi{\\l}o{\\'{s}}, Piotr and O'Neil, Jane\nauthor:\n"
      assert_equal POST.lines.length + 1, text.lines.length

      _out, status = fill(dir)
      assert status.success?, 'second check run should find nothing to add'
    end
  end

  def test_filled_post_passes_check_posts_consistency
    with_volume do |dir, _path|
      fill(dir, '--fix')
      out, status = Open3.capture2e('ruby', CHECK_POSTS, '-d', dir)
      assert status.success?, out
    end
  end

  def test_prefix_suffix_and_caron_letters
    post = <<~MD
      ---
      title: Example
      abstract: An abstract.
      layout: inproceedings
      id: maaten11a
      author:
      - given: Laurens
        prefix: van der
        family: Maaten
      - given: Hal
        family: Daumé
        suffix: III
      - given: Tadej
        family: Štajner
      - given: Ozan
        family: İrsoy
      pdf: https://example.com/maaten11a.pdf
      ---
    MD
    with_volume(post) do |dir, path|
      out, status = fill(dir, '--fix')
      assert status.success?, out
      assert_include File.read(path, encoding: 'UTF-8'),
                     "bibtex_author: van der Maaten, Laurens and Daum{\\'{e}}, III, Hal and " \
                     "{\\v{S}}tajner, Tadej and {\\.{I}}rsoy, Ozan\n"
      out, status = Open3.capture2e('ruby', CHECK_POSTS, '-d', dir)
      assert status.success?, out
    end
  end

  def test_unmappable_letter_is_an_error_and_writes_nothing
    post = POST.sub('family: Miłoś', "family: Mi\u0237oś")
    with_volume(post) do |dir, path|
      out, status = fill(dir, '--fix')
      assert_equal 2, status.exitstatus, out
      assert_include out, 'U+0237'
      assert_equal post, File.read(path, encoding: 'UTF-8')
    end
  end
end
