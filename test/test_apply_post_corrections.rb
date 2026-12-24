#!/usr/bin/env ruby

require 'test/unit'
require 'tmpdir'
require 'open3'
require 'fileutils'
require 'yaml'

class TestApplyPostCorrections < Test::Unit::TestCase
  APPLY = File.expand_path('../lib/apply_post_corrections.rb', __dir__)

  POST = <<~MD
    ---
    title: Example
    abstract: Experiments on 14 real- word large-scale data sets with $F_\\\\beta$.
    layout: inproceedings
    id: shen13
    author:
    - given: Karim Abou-
      family: Moustafa
    ---
  MD

  ENTRIES = [
    { 'volume' => 'v29', 'post' => '2013-10-21-shen13.md',
      'old' => '14 real- word large-scale', 'new' => '14 real-world large-scale',
      'reason' => 'typo' },
    { 'volume' => 'v29', 'post' => '2013-10-21-shen13.md',
      'old' => "- given: Karim Abou-\n  family: Moustafa\n",
      'new' => "- given: Karim\n  family: Abou-Moustafa\n", 'reason' => 'split name' },
    { 'volume' => 'v29', 'post' => '2013-10-21-shen13.md',
      'old' => '$F_\\\\beta$', 'new' => '$F_\\beta$', 'reason' => 'double backslash' },
    { 'volume' => 'v30', 'post' => 'other.md', 'old' => 'x', 'new' => 'y', 'reason' => 'other volume' },
  ].freeze

  def with_volume(entries = ENTRIES)
    Dir.mktmpdir do |root|
      dir = File.join(root, 'v29')
      FileUtils.mkdir_p(File.join(dir, '_posts'))
      path = File.join(dir, '_posts', '2013-10-21-shen13.md')
      File.write(path, POST, encoding: 'UTF-8')
      corrections = File.join(root, 'corrections.yml')
      File.write(corrections, entries.to_yaml, encoding: 'UTF-8')
      yield dir, path, corrections
    end
  end

  def apply(dir, corrections, *args)
    Open3.capture2e('ruby', APPLY, '-c', corrections, '-d', dir, *args)
  end

  def test_check_mode_reports_and_does_not_write
    with_volume do |dir, path, corrections|
      out, status = apply(dir, corrections)
      assert_equal 1, status.exitstatus, out
      assert_include out, '3 correction(s) pending for v29'
      assert_equal POST, File.read(path, encoding: 'UTF-8')
    end
  end

  def test_fix_applies_only_this_volume_and_is_idempotent
    with_volume do |dir, path, corrections|
      out, status = apply(dir, corrections, '--fix')
      assert status.success?, out
      text = File.read(path, encoding: 'UTF-8')
      assert_include text, '14 real-world large-scale'
      assert_include text, "- given: Karim\n  family: Abou-Moustafa\n"
      assert_include text, 'with $F_\\beta$.'
      assert_not_include text, '\\\\beta'

      out, status = apply(dir, corrections)
      assert status.success?, out
      assert_include out, 'already applied'
      assert_equal text, File.read(path, encoding: 'UTF-8')
    end
  end

  def test_unmatched_entry_writes_nothing
    bad = ENTRIES + [{ 'volume' => 'v29', 'post' => '2013-10-21-shen13.md',
                       'old' => 'not in the post', 'new' => 'z', 'reason' => 'stale' }]
    with_volume(bad) do |dir, path, corrections|
      out, status = apply(dir, corrections, '--fix')
      assert_equal 2, status.exitstatus, out
      assert_include out, 'occurs 0 times'
      assert_equal POST, File.read(path, encoding: 'UTF-8')
    end
  end

  def test_correction_that_breaks_yaml_writes_nothing
    bad = [{ 'volume' => 'v29', 'post' => '2013-10-21-shen13.md',
             'old' => '14 real- word', 'new' => '14 real: word', 'reason' => 'colon in a plain scalar' }]
    with_volume(bad) do |dir, path, corrections|
      out, status = apply(dir, corrections, '--fix')
      assert_equal 2, status.exitstatus, out
      assert_include out, 'does not parse'
      assert_equal POST, File.read(path, encoding: 'UTF-8')
    end
  end

  def test_volume_without_entries_passes
    with_volume do |dir, _path, corrections|
      out, status = apply(dir, corrections, '--volume', 'v31')
      assert status.success?, out
      assert_include out, 'no corrections for v31'
    end
  end
end
