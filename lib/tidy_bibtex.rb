#!/usr/bin/env ruby

require 'optparse'
require 'yaml'
require_relative 'pdf_wrap_hyphens'
require_relative 'text_field_artifacts'

class BibTeXCleaner
  def initialize
    @options = {
      :strict => false,
      :verbose => false,
      :quiet => false,
      :interactive => false,
      :fix_percent => false,
      :fix_wrap_hyphens => false,
      :fix_textbackslash => false,
      :fix_author_commas => false,
      :fix_all => false,
      :dry_run => false
    }
  end

  def parse_options
    parser = OptionParser.new do |parser|
      parser.banner = "Usage: tidy_bibtex.rb [INPUT [OUTPUT]] [options]"
      
      parser.on("--strict", "Strict mode - fail on any issues found") do
        @options[:strict] = true
      end
      
      parser.on("--verbose", "Verbose output") do
        @options[:verbose] = true
      end
      
      parser.on("--quiet", "Quiet mode") do
        @options[:quiet] = true
      end
      
      parser.on("--interactive", "Interactive mode for fixing issues") do
        @options[:interactive] = true
      end
      
      parser.on("--fix-percent", "Fix unescaped % characters in abstracts and titles") do
        @options[:fix_percent] = true
      end

      parser.on("--fix-wrap-hyphens", "Fix PDF line-wrap hyphens (e.g. knowl- edge → knowledge)") do
        @options[:fix_wrap_hyphens] = true
      end

      parser.on("--fix-textbackslash", "Fix over-escaped \\textbackslash{} → \\ (e.g. \\log)") do
        @options[:fix_textbackslash] = true
      end
      
      parser.on("--check-author-commas", "Check for empty author fields (double commas) - reports only") do
        @options[:check_author_commas] = true
      end
      
      parser.on("--fix-all", "Apply all automatic fixes") do
        @options[:fix_all] = true
      end

      parser.on("--dry-run", "Report issues only; do not write any output file") do
        @options[:dry_run] = true
      end
      
      parser.on("-h", "--help", "Show this help message") do
        puts parser
        exit
      end
    end

    begin
      parser.parse!
    rescue OptionParser::InvalidOption, OptionParser::MissingArgument => e
      STDERR.puts "Error: #{e.message}"
      STDERR.puts parser
      exit 1
    end
  end

  def run
    parse_options

    mutating = @options[:fix_percent] || @options[:fix_wrap_hyphens] ||
               @options[:fix_textbackslash] || @options[:fix_all] || @options[:interactive]
    if @options[:dry_run] && mutating
      STDERR.puts "Error: --dry-run cannot be combined with --fix-percent, --fix-wrap-hyphens, --fix-textbackslash, --fix-all, or --interactive"
      exit 1
    end
    
    # Auto-detect single BibTeX file if no arguments provided
    if ARGV.length == 0
      bib_files = find_bib_files
      if bib_files.length == 0
        STDERR.puts "Error: No BibTeX files found in current directory"
        exit 1
      elsif bib_files.length > 1
        STDERR.puts "Error: Multiple BibTeX files found. Please specify which one to process:"
        bib_files.each { |f| STDERR.puts "  #{f}" }
        exit 1
      else
        input_file = bib_files[0]
        output_file = input_file.sub(/\.bib$/, '_cleaned.bib')
        puts "Auto-detected BibTeX file: #{input_file}" unless @options[:quiet]
        puts "Output file: #{output_file}" unless @options[:quiet] || @options[:dry_run]
      end
    elsif ARGV.length == 1 && @options[:dry_run]
      input_file = ARGV[0]
      output_file = nil
    elsif ARGV.length < 2
      STDERR.puts "Error: Input and output files required (or use --dry-run with INPUT only)"
      STDERR.puts "Usage: tidy_bibtex.rb [INPUT OUTPUT] [options]"
      STDERR.puts "       tidy_bibtex.rb INPUT --dry-run [options]"
      STDERR.puts "       tidy_bibtex.rb [options]  # Auto-detect single .bib file"
      exit 1
    else
      input_file = ARGV[0]
      output_file = ARGV[1]
    end
    
    unless File.exist?(input_file)
      STDERR.puts "Error: Input file '#{input_file}' not found"
      exit 1
    end
    
    puts "Input file: #{input_file}" unless @options[:quiet]
    if @options[:dry_run]
      puts "Dry run: no output file will be written" unless @options[:quiet]
    else
      puts "Output file: #{output_file}" unless @options[:quiet]
    end
    
    # Try to read with UTF-8, fall back to other encodings if needed
    begin
      content = File.read(input_file, encoding: 'UTF-8')
    rescue Encoding::InvalidByteSequenceError, Encoding::UndefinedConversionError
      # If UTF-8 fails, try with binary mode and force UTF-8 encoding
      content = File.read(input_file, encoding: 'binary').force_encoding('UTF-8')
      unless content.valid_encoding?
        # If still invalid, try ISO-8859-1 (Latin-1) and convert to UTF-8
        content = File.read(input_file, encoding: 'ISO-8859-1:UTF-8')
      end
    end
    
    issues_found = []
    fixes_applied = []
    
    # Check for unescaped % characters in abstracts and titles
    if @options[:fix_percent] || @options[:fix_all]
      percent_issues = find_unescaped_percent(content)
      if percent_issues.any?
        issues_found.concat(percent_issues)
        if @options[:interactive]
          if ask_fix("Found #{percent_issues.length} unescaped % characters. Fix them?")
            content = fix_unescaped_percent(content)
            fixes_applied << "Fixed #{percent_issues.length} unescaped % characters"
          end
        else
          content = fix_unescaped_percent(content)
          fixes_applied << "Fixed #{percent_issues.length} unescaped % characters"
        end
      end
    else
      percent_issues = find_unescaped_percent(content)
      issues_found.concat(percent_issues)
    end

    # PDF line-wrap hyphens: "knowl- edge" / "state- of-the-art"
    wrap_issues = find_pdf_wrap_hyphens(content)
    if wrap_issues.any?
      issues_found.concat(wrap_issues)
      if @options[:fix_wrap_hyphens] || @options[:fix_all]
        if @options[:interactive]
          if ask_fix("Found #{wrap_issues.length} PDF wrap hyphen(s). Fix them?")
            content, n = PdfWrapHyphens.fix(content)
            fixes_applied << "Fixed #{n} PDF wrap hyphen(s)"
          end
        else
          content, n = PdfWrapHyphens.fix(content)
          fixes_applied << "Fixed #{n} PDF wrap hyphen(s)"
        end
      end
    end

    # Over-escaped \textbackslash{} → \  (e.g. \textbackslash{}log → \log)
    textbackslash_issues = find_textbackslash(content)
    if textbackslash_issues.any?
      issues_found.concat(textbackslash_issues)
      if @options[:fix_textbackslash] || @options[:fix_all]
        if @options[:interactive]
          if ask_fix("Found #{textbackslash_issues.length} \\textbackslash over-escape(s). Fix them?")
            content, n = fix_textbackslash(content)
            fixes_applied << "Fixed #{n} \\textbackslash over-escape(s)"
          end
        else
          content, n = fix_textbackslash(content)
          fixes_applied << "Fixed #{n} \\textbackslash over-escape(s)"
        end
      end
    end
    
    # Check for author/editor field comma issues - report only, don't fix
    if @options[:check_author_commas] || @options[:fix_all]
      comma_issues, comma_notices = find_empty_author_fields(content)
      if comma_notices.any?
        puts "Mononym author(s) noted (no action needed):" unless @options[:quiet]
        comma_notices.each { |n| puts "  - #{n}" unless @options[:quiet] }
      end
      if comma_issues.any?
        issues_found.concat(comma_issues)
        puts "Found #{comma_issues.length} potentially malformed author field(s) that need manual review:" unless @options[:quiet]
        comma_issues.each { |issue| puts "  - #{issue}" unless @options[:quiet] }
      end
    else
      comma_issues, comma_notices = find_empty_author_fields(content)
      issues_found.concat(comma_issues)
      # Notices are informational only — not added to issues_found
    end
    
    # Check for unmatched braces in title fields - report only, don't fix
    brace_issues = find_unmatched_braces(content)
    if brace_issues.any?
      issues_found.concat(brace_issues)
      if @options[:fix_all]
        puts "\nFound #{brace_issues.length} unmatched braces in title fields that need MANUAL FIXES:" unless @options[:quiet]
        puts "  (Multi-line titles may have closing brace on next line - check context)" unless @options[:quiet]
        brace_issues.each do |issue|
          puts "  - #{issue}" unless @options[:quiet]
        end
      end
    end
    
    # Check for triple backslashes - report only, don't fix
    triple_backslash_issues = find_triple_backslashes(content)
    if triple_backslash_issues.any?
      issues_found.concat(triple_backslash_issues)
      if @options[:fix_all]
        puts "\nFound #{triple_backslash_issues.length} triple backslash sequences that need MANUAL FIXES:" unless @options[:quiet]
        puts "  (Common issue: \\\\\\\% should be \\%)" unless @options[:quiet]
        triple_backslash_issues.each do |issue|
          puts "  #{issue}" unless @options[:quiet]
        end
      end
    end
    
    # Check for double backslashes - report as warnings
    double_backslash_issues = find_double_backslashes(content)
    if double_backslash_issues.any?
      issues_found.concat(double_backslash_issues)
      if @options[:fix_all] || @options[:verbose]
        puts "\nFound #{double_backslash_issues.length} double backslash sequences to REVIEW:" unless @options[:quiet]
        puts "  (May be intentional for \\\\, but \\\\% should usually be \\%)" unless @options[:quiet]
        double_backslash_issues.each do |issue|
          puts "  #{issue}" unless @options[:quiet]
        end
      end
    end
    
    # Report issues found
    if issues_found.any?
      puts "\nIssues found:" unless @options[:quiet]
      issues_found.each do |issue|
        puts "  - #{issue}" unless @options[:quiet]
      end
      
      if @options[:strict] && fixes_applied.empty?
        STDERR.puts "\nError: Issues found in strict mode and no fixes applied"
        unless @options[:quiet]
          puts "\nHint: unescaped %, PDF wrap hyphens, and \\textbackslash can be fixed with:"
          puts "  pmlint --fix"
          puts "  # or: ruby tidy_bibtex.rb --fix-percent --fix-wrap-hyphens --fix-textbackslash INPUT OUTPUT"
        end
        exit 1
      end
    end
    
    # Report fixes applied
    if fixes_applied.any?
      puts "\nFixes applied:" unless @options[:quiet]
      fixes_applied.each do |fix|
        puts "  - #{fix}" unless @options[:quiet]
      end
    end
    
    unless @options[:dry_run]
      # Write cleaned file
      File.write(output_file, content, encoding: 'UTF-8')
      puts "Cleaned file written to #{output_file}" unless @options[:quiet]
    end
    
    if issues_found.any? && fixes_applied.empty? && !@options[:strict]
      puts "\nWarning: Issues found but no fixes applied."
      puts "  - Use --fix-percent or --fix-all to automatically fix unescaped % characters"
      puts "  - Use --fix-wrap-hyphens or --fix-all for PDF line-wrap hyphens (knowl- edge)"
      puts "  - Use --fix-textbackslash or --fix-all for \\textbackslash{} → \\ (e.g. \\log)"
      puts "  - Unmatched braces in title fields REQUIRE MANUAL REVIEW AND FIXES"
      puts "  - Malformed author fields (space between commas, e.g. \", ,\") REQUIRE MANUAL REVIEW AND FIXES"
      puts "  - Mononym authors (no space between commas, e.g. \"Sukarno,,\") are CORRECT and need no fix"
      puts "  - Triple backslashes (e.g., \\\\\\\%) REQUIRE MANUAL FIXES (should be \\%)"
      puts "  - Double backslashes (e.g., \\\\%) should be REVIEWED (usually should be \\%)"
    end
  end

  private

  def find_pdf_wrap_hyphens(content)
    issues = []
    PdfWrapHyphens.each_occurrence(content) do |left, right, lineno, _preview|
      detail = PdfWrapHyphens.decision_detail(left, right)
      action = case detail[:action]
               when :keep_hyphen then "keep hyphen/#{detail[:reason]}"
               when :drop_hyphen then "drop hyphen/#{detail[:reason]}"
               when :leave then "leave/#{detail[:reason]}"
               else "join/#{detail[:reason]}"
               end
      issues << "Line #{lineno}: PDF wrap hyphen \"#{left}- #{right}\" (would #{action})"
    end
    issues
  end

  # Prefer consuming optional {}, else require a non-letter boundary so we do not
  # leave "{}log" behind when replacing \textbackslash{}log → \log.
  TEXTBACKSLASH_RE = TextFieldArtifacts::TEXTBACKSLASH_RE

  def find_textbackslash(content)
    issues = []
    content.each_line.with_index(1) do |line, lineno|
      n = line.scan(TEXTBACKSLASH_RE).length
      next if n.zero?
      issues << "Line #{lineno}: #{n} \\textbackslash over-escape(s) (would replace with \\)"
    end
    issues
  end

  def fix_textbackslash(content)
    count = 0
    fixed = content.gsub(TEXTBACKSLASH_RE) do
      count += 1
      '\\'
    end
    [fixed, count]
  end

  def find_unescaped_percent(content)
    issues = []
    lines = content.split("\n")
    
    lines.each_with_index do |line, index|
      # Look for % characters in abstract and title fields that aren't already escaped
      if line.match(/^\s*(abstract|title)\s*=\s*\{.*[^\\]%.*\}.*$/)
        # Count unescaped % characters
        unescaped_count = line.scan(/[^\\]%/).length
        if unescaped_count > 0
          issues << "Line #{index + 1}: #{unescaped_count} unescaped % character(s) in #{line.match(/^\s*(\w+)\s*=/)[1]} field"
        end
      end
    end
    
    issues
  end

  def fix_unescaped_percent(content)
    lines = content.split("\n")
    
    lines.map! do |line|
      if line.match(/^\s*(abstract|title)\s*=\s*\{.*[^\\]%.*\}.*$/)
        # Replace unescaped % with \% in abstract and title fields
        line.gsub(/([^\\])%/, '\1\\%')
      else
        line
      end
    end
    
    lines.join("\n")
  end

  def find_empty_author_fields(content)
    issues = []
    notices = []
    lines = content.split("\n")

    lines.each_with_index do |line, index|
      next unless line.match(/^\s*(?:author|editor)\s*=\s*\{/)

      # Mononym: double comma with no whitespace between (e.g. "Sukarno,,").
      # This is correct BibTeX — the parser treats everything before the first
      # comma as the family name and the (empty) part after as the given name,
      # producing given: "" and family: "Sukarno".  No fix required.
      if line.match(/[^,\s],,/)
        notices << "Line #{index + 1}: Mononym (no given name) — \",,\" is correct BibTeX for a single-name author (given name will be stored as empty string)"
      end

      # Malformed: comma then whitespace then comma (e.g. "Doe, , and Smith").
      # This usually indicates an accidental blank slot in the author list.
      if line.match(/,\s+,/)
        issues << "Line #{index + 1}: Possible malformed author field — space between commas may indicate an accidental blank entry in the author list"
      end
    end

    [issues, notices]
  end

  # Removed fix_empty_author_fields method - we don't auto-fix author issues

  def find_unmatched_braces(content)
    issues = []
    lines = content.split("\n")
    
    in_title = false
    title_start_line = 0
    brace_count = 0
    
    lines.each_with_index do |line, index|
      if line.match(/^\s*title\s*=\s*\{/)
        # Start of a title field
        in_title = true
        title_start_line = index + 1
        brace_count = line.count('{') - line.count('}')
        
        # If title completes on this line (ends with },)
        if brace_count == 0 && line.match(/\},\s*$/)
          # Title is balanced and complete
          in_title = false
        end
      elsif in_title
        # Continuation of title field
        prev_line_braces = line.count('{') - line.count('}')
        brace_count += prev_line_braces
        
        # Check if we've reached the end of the title field
        # Title ends when we hit another field starting line OR when braces balance with },
        if line.match(/^\s*\w+\s*=/)
          # Hit next field - title should have been closed already
          if brace_count != 0
            # Calculate total opening and closing braces in title
            total_opening = brace_count + prev_line_braces
            total_closing = prev_line_braces
            issues << "Line #{title_start_line}: Unmatched braces in title field (#{brace_count} net extra #{brace_count > 0 ? 'opening' : 'closing'} brace#{brace_count.abs > 1 ? 's' : ''})"
          end
          in_title = false
          brace_count = 0
        elsif brace_count == 0
          # Braces balanced - title field complete
          in_title = false
          brace_count = 0
        end
      end
    end
    
    issues
  end

  def find_triple_backslashes(content)
    issues = []
    lines = content.split("\n")
    
    lines.each_with_index do |line, index|
      # Look for three or more consecutive backslashes
      # Common issues: \\\% (should be \%), \\\times (should be \times)
      if line.match(/\\\\\\/)
        # Show the problematic part with context
        line_preview = line.strip
        line_preview = line_preview[0..80] + "..." if line_preview.length > 80
        issues << "Line #{index + 1}: Triple backslash found - likely should be single backslash\n    Context: #{line_preview}"
      end
    end
    
    issues
  end

  def find_double_backslashes(content)
    issues = []
    lines = content.split("\n")
    
    lines.each_with_index do |line, index|
      # Look for double backslashes that aren't line breaks or intentional
      # Skip if it's \\\\ (which we flag separately) or \\ at end of line (line break)
      if line.match(/\\\\/) && !line.match(/\\\\\\/) && !line.match(/\\\\\s*$/)
        # Common issues: \\% (should be \%), \\times (should be \times)
        # But \\ at end of line is valid for line breaks in tables
        line_preview = line.strip
        line_preview = line_preview[0..80] + "..." if line_preview.length > 80
        issues << "Line #{index + 1}: Double backslash found - review if intentional\n    Context: #{line_preview}"
      end
    end
    
    issues
  end

  def ask_fix(question)
    print "#{question} (y/n): "
    response = STDIN.gets.chomp.downcase
    response == 'y' || response == 'yes'
  end

  def find_bib_files
    bib_files = []
    Dir.glob("*.bib").each do |file|
      bib_files << file
    end
    bib_files.sort
  end
end

# Run the cleaner
if __FILE__ == $0
  cleaner = BibTeXCleaner.new
  cleaner.run
end
