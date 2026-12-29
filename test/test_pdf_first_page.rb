#!/usr/bin/env ruby

require 'test/unit'
require 'tmpdir'
require_relative '../lib/pdf_first_page'

class TestPdfFirstPage < Test::Unit::TestCase
  def volumes(text)
    PdfFirstPage.header_volumes(text)
  end

  def test_header_forms
    assert_equal [357], volumes("Proceedings of Machine Learning Research vol 357:1–20, 2026   NeSy\n")
    assert_equal [357], volumes("\n  Proceedings of Machine Learning Research 357:1-20, 2026\n")
    assert_equal [284], volumes("ProceedingsofMachineLearningResearchvol284:1–5,202620thConference\n")
    assert_equal [], volumes("Proceedings of Machine Learning Research vol TBD:1–20, 2026\n")
    assert_equal [], volumes("A Title\n")
  end

  def test_stamped_header_reports_both
    assert_equal [284, 357], volumes("Proceedings of Machine Learning Research vol 284:1–5, 2026\n" \
                                     "Proceedings of Machine Learning Research vol 357:1-5, 2026\n")
  end

  def test_footer_forms
    assert_equal [267], volumes("A Title\n Vancouver, Canada. PMLR 267, 2025. Copyright 2025 by the author(s).\n")
    assert_equal [258], volumes("A Title\n Thailand. PMLR: Volume 258. Copyright 2025 by the author(s).\n")
  end

  def test_references_on_the_first_page_are_ignored
    body = "Title\n" * 8
    assert_equal [], volumes("#{body}Proceedings of Machine Learning Research, 202:1–20, 2023.\n")
    assert_equal [], volumes("#{body}In ICML. PMLR 202, 2023.\n")
  end

  def test_page_count
    assert_equal 20, PdfFirstPage.page_count('1--20')
    assert_equal 21, PdfFirstPage.page_count('{4-24}')
    assert_equal 10, PdfFirstPage.page_count('11 – 20')
    assert_equal 1, PdfFirstPage.page_count('7')
    assert_nil PdfFirstPage.page_count('i--xii')
    assert_nil PdfFirstPage.page_count('20--1')
    assert_nil PdfFirstPage.page_count(nil)
  end

  # Stand-ins for Poppler, so that its output is parsed whatever is installed.
  def test_poppler
    Dir.mktmpdir do |dir|
      File.write("#{dir}/pdftotext", "#!/bin/sh\necho 'Proceedings of Machine Learning Research vol 5:1-3, 2026'\n")
      File.write("#{dir}/pdfinfo", "#!/bin/sh\necho 'Title: x'\necho 'Pages:           3'\n")
      File.chmod(0o755, "#{dir}/pdftotext", "#{dir}/pdfinfo")
      File.write("#{dir}/a.pdf", 'x')
      path = ENV['PATH']
      begin
        ENV['PATH'] = "#{dir}:#{path}"
        assert_equal :poppler, PdfFirstPage.extractor
        info = PdfFirstPage.read_all(["#{dir}/a.pdf"])["#{dir}/a.pdf"]
        assert_equal 3, info.pages
        assert_equal [5], volumes(info.text)
      ensure
        ENV['PATH'] = path
      end
    end
  end
end
