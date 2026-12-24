#!/usr/bin/env ruby
# frozen_string_literal: true

require 'minitest/autorun'
require 'tmpdir'
require 'open3'
require 'fileutils'

class TestRestoreNamePrefixes < Minitest::Test
  TOOL = File.expand_path('../lib/restore_name_prefixes.rb', __dir__)

  POST = <<~MD
    ---
    title: Prefix Fixture
    bibtex_author: Alaa, Ahmed and van der Schaar, Mihaela and Van den Broeck, Guy and
      richard baraniuk
    author:
    - given: Ahmed
      family: Alaa
    - given: Mihaela
      family: Schaar
    - given: Guy
      family: Broeck
    - given: ''
      family: Baraniuk
    id: alaa26a
    ---
  MD

  def run_tool(dir, *args)
    Open3.capture2e('ruby', TOOL, '-d', dir, *args)
  end

  def with_volume
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p(File.join(dir, '_posts'))
      path = File.join(dir, '_posts', '2026-04-06-alaa26a.md')
      File.write(path, POST)
      yield dir, path
    end
  end

  def test_check_mode_lists_particles_only_and_writes_nothing
    with_volume do |dir, path|
      out, status = run_tool(dir)
      assert_equal 1, status.exitstatus
      assert_match(/Mihaela Schaar gets prefix "van der"/, out)
      assert_match(/Guy Broeck gets prefix "Van den"/, out)
      assert_match(/"richard" is not a particle/, out)
      assert_equal POST, File.read(path)
    end
  end

  def test_fix_adds_prefix_after_family
    with_volume do |dir, path|
      _out, status = run_tool(dir, '--fix')
      assert_equal 0, status.exitstatus
      text = File.read(path)
      assert_includes text, "  family: Schaar\n  prefix: van der\n"
      assert_includes text, "  family: Broeck\n  prefix: Van den\n"
      assert_includes text, "- given: ''\n  family: Baraniuk\nid:"
      _out, status = run_tool(dir)
      assert_equal 0, status.exitstatus
    end
  end
end
