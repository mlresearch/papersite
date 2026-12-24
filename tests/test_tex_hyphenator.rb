#!/usr/bin/env ruby
# frozen_string_literal: true

# Regression tests for TexHyphenator + PdfWrapHyphens TeX join signal,
# YAML load failures, and the fix() rewriter.
# Run: ruby tests/test_tex_hyphenator.rb

require 'set'
require 'tmpdir'
require_relative '../lib/tex_hyphenator'
require_relative '../lib/pdf_wrap_hyphens'

ERRORS = []

def assert(name, cond)
  if cond
    puts "  ✓ #{name}"
    true
  else
    puts "  ✗ #{name}"
    ERRORS << name
    false
  end
end

def assert_eq(name, got, want)
  assert("#{name} (got=#{got.inspect} want=#{want.inspect})", got == want)
end

def assert_raises(name, pattern)
  begin
    yield
    assert("#{name} (expected raise matching #{pattern.inspect})", false)
  rescue StandardError => e
    assert("#{name} (#{e.class}: #{e.message})", e.message.match?(pattern))
  end
end

MINIMAL_YAML = <<~YAML
  function_left:
    - to
  compound_right:
    - supervised
  tex_hyphenation:
    enabled: false
YAML

puts '=== TexHyphenator ==='
pat = File.expand_path('../lib/hyphenation/hyph-en-us.pat.txt', __dir__)
hyp = File.expand_path('../lib/hyphenation/hyph-en-us.hyp.txt', __dir__)
h = TexHyphenator.new(pat, exceptions_path: hyp)

assert_eq 'knowledge breaks', h.hyphenate('knowledge'), [5]
assert 'knowl|edge break', h.break_between?('knowl', 'edge')
assert 'opti|mal break', h.break_between?('opti', 'mal')
assert 're|lationship break', h.break_between?('re', 'lationship')
assert 'in|variant break', h.break_between?('in', 'variant')
assert 'no to|program break', !h.break_between?('to', 'program')
assert_eq 'exception ta-ble', h.hyphenate('table'), [2]

puts
puts '=== PdfWrapHyphens + TeX ==='
PdfWrapHyphens.reload!
assert 'tex hyphenator loaded', !PdfWrapHyphens.tex_hyphenator.nil?

assert_eq 'knowl- edge → join/tex', PdfWrapHyphens.decision_detail('knowl', 'edge'),
          { action: :join, reason: 'tex_hyphenation' }
assert_eq 'in- variant → join/tex (overrides function_left)',
          PdfWrapHyphens.decision_detail('in', 'variant'),
          { action: :join, reason: 'tex_hyphenation' }
assert_eq 'the- oretical → join/tex',
          PdfWrapHyphens.decision_detail('the', 'oretical')[:action], :join
assert_eq 'to- program → drop (function_left)',
          PdfWrapHyphens.decision_detail('to', 'program')[:action], :drop_hyphen
assert_eq 'semi- supervised → keep (compound_right)',
          PdfWrapHyphens.decision_detail('semi', 'supervised')[:action], :keep_hyphen
assert_eq 'state- of-the-art → keep',
          PdfWrapHyphens.decision_detail('state', 'of-the-art')[:action], :keep_hyphen
assert_eq 'co- occurrence → keep',
          PdfWrapHyphens.decision_detail('co', 'occurrence')[:action], :keep_hyphen
assert_eq 'co- ordinate → join',
          PdfWrapHyphens.decision_detail('co', 'ordinate')[:action], :join
assert_eq 'heterogene- ity--- → join (em-dash run)',
          PdfWrapHyphens.decision_detail('heterogene', 'ity---')[:action], :join
assert_eq 'state- of- → keep (mid-compound trailing hyphen)',
          PdfWrapHyphens.decision_detail('state', 'of-')[:action], :keep_hyphen
assert_eq 'per- forms → join (forms not compound_right)',
          PdfWrapHyphens.decision_detail('per', 'forms')[:action], :join
assert_eq 'closed- form → keep',
          PdfWrapHyphens.decision_detail('closed', 'form')[:action], :keep_hyphen
assert_eq 'well- known → keep',
          PdfWrapHyphens.decision_detail('well', 'known')[:action], :keep_hyphen
assert_eq 'mean- field → keep',
          PdfWrapHyphens.decision_detail('mean', 'field')[:action], :keep_hyphen
assert_eq 'cross- community → keep',
          PdfWrapHyphens.decision_detail('cross', 'community')[:action], :keep_hyphen
assert_eq 'high- market → keep',
          PdfWrapHyphens.decision_detail('high', 'market')[:action], :keep_hyphen
assert_eq 'value ending in "-" before a YAML key → untouched',
          PdfWrapHyphens.fix("- given: Karim Abou-\n  family: Moustafa\n"), ["- given: Karim Abou-\n  family: Moustafa\n", 0]
assert_eq 'cross-line wrap still joined',
          PdfWrapHyphens.fix("in the mean-\n  field dynamics")[0], 'in the mean-field dynamics'
assert_eq 'fix heterogene- ity---',
          PdfWrapHyphens.fix('heterogene- ity---the')[0], 'heterogeneity---the'

assert_eq 'large- and small-size → untouched (suspended hyphen)',
          PdfWrapHyphens.fix('large- and small-size networks'), ['large- and small-size networks', 0]
assert_eq 'first- or second-order → untouched (suspended hyphen)',
          PdfWrapHyphens.fix('first- or second-order')[0], 'first- or second-order'
assert_eq 'suspended hyphen is not reported',
          (n = 0; PdfWrapHyphens.each_occurrence("why large- and\n  small-size") { n += 1 }; n), 0
assert_eq 'thous- and → join (left is not a word)',
          PdfWrapHyphens.fix('a thous- and')[0], 'a thousand'
assert_eq 'intra- and inter- → untouched (suspended prefix)',
          PdfWrapHyphens.fix('both intra- and inter-diverse'), ['both intra- and inter-diverse', 0]
assert_eq 'vect- or → join (completes a word)',
          PdfWrapHyphens.fix('a feature vect- or of')[0], 'a feature vector of'
assert_eq 'noisily- annotated → keep (two words)',
          PdfWrapHyphens.fix('massive, noisily- annotated datasets')[0], 'massive, noisily-annotated datasets'
assert_eq 'under- allocated → keep (two words)',
          PdfWrapHyphens.fix('over- or under- allocated')[0], 'over- or under-allocated'
assert_eq 'Karhu- nen → join (name wrap)',
          PdfWrapHyphens.fix('Karhu- nen')[0], 'Karhunen'
assert_eq 'well- specified → keep (two words, -ied stem)',
          PdfWrapHyphens.fix('problems are well- specified.')[0], 'problems are well-specified.'
assert_eq 'zero- sum → keep (two words, 3-letter right)',
          PdfWrapHyphens.fix('a robust zero- sum game')[0], 'a robust zero-sum game'
assert_eq 'healthcare- associated → keep (unknown left compound)',
          PdfWrapHyphens.fix('predicting healthcare- associated infections')[0],
          'predicting healthcare-associated infections'
assert_eq 'values- the → left unchanged (lost dash)',
          PdfWrapHyphens.fix('parameter values- the data contain')[0], 'parameter values- the data contain'
assert_eq 'eigenvector- versus → suspended hyphen',
          PdfWrapHyphens.fix('of eigenvector- versus subspace-based')[0], 'of eigenvector- versus subspace-based'
assert_eq 'low- as well as high- → suspended hyphen',
          PdfWrapHyphens.fix('in low- as well as high-dimensional')[0], 'in low- as well as high-dimensional'
assert_eq 'ide- as → join (as completes a word)',
          PdfWrapHyphens.fix('new ide- as here')[0], 'new ideas here'
assert_eq 'per- form → join (compound_right but perform is a word)',
          PdfWrapHyphens.fix('to per- form well')[0], 'to perform well'
assert_eq 'closed- form → keep (compound_right)',
          PdfWrapHyphens.fix('a closed- form solution')[0], 'a closed-form solution'
assert_eq 'human- from machine-generated → suspended hyphen',
          PdfWrapHyphens.fix('distinguish human- from machine-generated text')[0],
          'distinguish human- from machine-generated text'
assert_eq 'multi- variate → join (extras)',
          PdfWrapHyphens.fix('to multi- variate outputs')[0], 'to multivariate outputs'
assert_eq 'agen- tic → join (extras)',
          PdfWrapHyphens.fix('progress in agen- tic AI')[0], 'progress in agentic AI'
assert_eq 'pro- of → join (completes a word)',
          PdfWrapHyphens.fix('the pro- of is short')[0], 'the proof is short'

assert_eq 'abc- mart → keep (not a word)',
          PdfWrapHyphens.decision_detail('abc', 'mart')[:action], :keep_hyphen
assert_eq 'algo- rithm → join (word)',
          PdfWrapHyphens.decision_detail('algo', 'rithm')[:action], :join
assert_eq 'algo- rithms → join (inflected word)',
          PdfWrapHyphens.decision_detail('algo', 'rithms')[:action], :join
assert_eq 'co- ordinate → join (extras)',
          PdfWrapHyphens.decision_detail('co', 'ordinate')[:action], :join
assert_eq 'on- line → join (extras)',
          PdfWrapHyphens.decision_detail('on', 'line')[:action], :join
assert_eq 'op- timality → join (-ity stem)',
          PdfWrapHyphens.decision_detail('op', 'timality')[:action], :join
assert_eq 'us- ing → join (using → use)',
          PdfWrapHyphens.decision_detail('us', 'ing')[:action], :join
assert_eq 'of- magnitude → drop (function_left after failed TeX join)',
          PdfWrapHyphens.decision_detail('of', 'magnitude')[:action], :drop_hyphen
assert 'fix keeps abc-mart',
       PdfWrapHyphens.fix('as abc- mart using')[0].include?('abc-mart')
assert 'fix does not invent abcmart',
       !PdfWrapHyphens.fix('as abc- mart using')[0].include?('abcmart')

puts
puts '=== Fail-open without TeX ==='
ENV['PMLR_DISABLE_TEX_HYPHEN'] = '1'
PdfWrapHyphens.reload!
assert 'tex hyphenator disabled', PdfWrapHyphens.tex_hyphenator.nil?
assert_eq 'knowl- edge still joins when TeX off',
          PdfWrapHyphens.decision('knowl', 'edge'), :join
# Without TeX, function_left applies to in- variant (less ideal, documented fail-open)
assert_eq 'in- variant drops when TeX off',
          PdfWrapHyphens.decision('in', 'variant'), :drop_hyphen
ENV.delete('PMLR_DISABLE_TEX_HYPHEN')
PdfWrapHyphens.reload!

puts
puts '=== fix() rewriter ==='
input = <<~BIB
  abstract = {To our knowl- edge this is state- of-the-art and semi- supervised.
  Also in- variant theory and a to- program note, plus co- occurrence and co- ordinate.}
BIB
fixed, n = PdfWrapHyphens.fix(input)
assert 'fix count > 0', n > 0
assert 'fix joins knowledge', fixed.include?('knowledge')
assert 'fix keeps state-of-the-art', fixed.include?('state-of-the-art')
assert 'fix keeps semi-supervised', fixed.include?('semi-supervised')
assert 'fix joins invariant (TeX)', fixed.include?('invariant')
assert 'fix drops to-program hyphen', fixed.include?('to program')
assert 'fix keeps co-occurrence', fixed.include?('co-occurrence')
assert 'fix joins coordinate', fixed.include?('coordinate')
assert 'fix leaves no letter- space lowercase', !fixed.match?(/[A-Za-z]- [a-z]/)
# Multi-pass: spaced compound fragments collapse
multi_in = 'state- of- the- art methods'
multi_out, multi_n = PdfWrapHyphens.fix(multi_in)
assert_eq 'multi-pass state-of-the-art', multi_out, 'state-of-the-art methods'
assert 'multi-pass needed more than one substitution', multi_n >= 2

puts
puts '=== YAML load failures ==='
assert 'compound_right non-empty', !PdfWrapHyphens.compound_right.empty?
assert 'function_left non-empty', !PdfWrapHyphens.function_left.empty?

Dir.mktmpdir('wrap_hyphen_yaml') do |dir|
  missing = File.join(dir, 'does-not-exist.yml')
  assert_raises('missing YAML raises', /Missing .*does-not-exist\.yml/) do
    PdfWrapHyphens.with_config_path(missing) { PdfWrapHyphens.reload! }
  end

  malformed = File.join(dir, 'malformed.yml')
  File.write(malformed, "function_left: [\n  - to\ncompound_right: [")
  assert_raises('malformed YAML raises', /YAML error loading/) do
    PdfWrapHyphens.with_config_path(malformed) { PdfWrapHyphens.reload! }
  end

  not_mapping = File.join(dir, 'list.yml')
  File.write(not_mapping, "- just\n- a\n- list\n")
  assert_raises('non-mapping YAML raises', /expected a mapping/) do
    PdfWrapHyphens.with_config_path(not_mapping) { PdfWrapHyphens.reload! }
  end

  empty_compound = File.join(dir, 'empty_compound.yml')
  File.write(empty_compound, <<~YAML)
    function_left:
      - to
    compound_right: []
  YAML
  assert_raises('empty compound_right raises', /compound_right must be a non-empty list/) do
    PdfWrapHyphens.with_config_path(empty_compound) { PdfWrapHyphens.reload! }
  end

  missing_function = File.join(dir, 'no_function.yml')
  File.write(missing_function, <<~YAML)
    compound_right:
      - supervised
  YAML
  assert_raises('missing function_left raises', /function_left must be a non-empty list/) do
    PdfWrapHyphens.with_config_path(missing_function) { PdfWrapHyphens.reload! }
  end

  # Valid alternate config still loads (and TeX can be disabled there)
  ok = File.join(dir, 'ok.yml')
  File.write(ok, MINIMAL_YAML)
  PdfWrapHyphens.with_config_path(ok) do
    PdfWrapHyphens.reload!
    assert_eq 'minimal config function_left', PdfWrapHyphens.function_left, ['to'].to_set
    assert_eq 'minimal config compound_right', PdfWrapHyphens.compound_right, ['supervised'].to_set
    assert 'minimal config disables TeX', PdfWrapHyphens.tex_hyphenator.nil?
  end
end

# Ensure production config restored after with_config_path
PdfWrapHyphens.reload!
assert 'production config restored', PdfWrapHyphens.compound_right.include?('occurrence')
assert 'production TeX restored', !PdfWrapHyphens.tex_hyphenator.nil?

puts
if ERRORS.empty?
  puts 'OK — all TeX hyphenation / wrap-hyphen decision tests passed'
  exit 0
else
  puts "FAILED: #{ERRORS.size}"
  ERRORS.each { |e| puts "  - #{e}" }
  exit 1
end
