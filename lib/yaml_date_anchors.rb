# frozen_string_literal: true

require 'date'

# Psych's Hash#to_yaml emits YAML anchors when the same Date object appears
# more than once (e.g. start: and conference.dates[0]). That is valid YAML,
# but GitHub's editor and casual edits often break the &N / *N pair.
#
# conference_dates dups Date objects before they are stored in the config
# hash. expand_text repairs already-published _config.yml files.
module YamlDateAnchors
  module_function

  def conference_dates(start_date, end_date)
    dates = if start_date.year == end_date.year
              start_date.upto(end_date).to_a
            else
              [start_date, end_date]
            end
    dates.map { |d| d.is_a?(Date) ? d.dup : d }
  end

  def needs_expand?(text)
    text.match?(/^\s*[\w.-]+:\s*&\d+\s+\d{4}-\d{2}-\d{2}\s*$/) ||
      text.match?(/^\s*-\s*\*\d+\s*$/)
  end

  # Expand "key: &1 2026-09-02" and "- *1" without re-dumping the whole file.
  def expand_text(text)
    anchors = {}
    out = text.gsub(/^(\s*[\w.-]+:\s*)&(\d+)\s+(\d{4}-\d{2}-\d{2})\s*$/) do
      anchors[Regexp.last_match(2)] = Regexp.last_match(3)
      "#{Regexp.last_match(1)}#{Regexp.last_match(3)}"
    end

    dangling = []
    out = out.gsub(/^(\s*-\s*)\*(\d+)\s*$/) do
      id = Regexp.last_match(2)
      if anchors.key?(id)
        "#{Regexp.last_match(1)}#{anchors[id]}"
      else
        dangling << id
        Regexp.last_match(0)
      end
    end

    unless dangling.empty?
      raise "dangling YAML date aliases: #{dangling.uniq.map { |i| "*#{i}" }.join(', ')}"
    end

    out
  end
end
