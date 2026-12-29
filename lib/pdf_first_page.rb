# First-page text and page counts of paper PDFs, for check_volume.rb.
#
# Uses whichever command-line tool is already installed: Poppler (pdftotext and
# pdfinfo) or Ghostscript, which comes with most TeX distributions. Neither is
# required; without one the caller skips the check.

require 'open3'
require 'timeout'

module PdfFirstPage
  Info = Struct.new(:text, :pages)

  # Seconds allowed for each PDF, so that a damaged file cannot stall the lint.
  TIMEOUT = 30
  WORKERS = 4
  # A PMLR header is at the top of the page. Looking no further avoids matching
  # a reference to another PMLR paper on the first page of a short paper.
  HEADER_LINES = 6

  # "Proceedings of Machine Learning Research vol 357:1-20, 2026"
  HEADER_RE = /ProceedingsofMachineLearningResearch,?(?:vol(?:ume)?\.?)?(\d+)(?=[:,])/i
  # "PMLR 267, 2025." and "PMLR: Volume 258." in ICML- and AISTATS-style footers
  FOOTER_RE = /PMLR:?(?:volume)?(\d+)(?=,(?:19|20)\d\d\.|\.)/i
  FOOTER_COPYRIGHT_RE = /Copyright(?:19|20)\d\dbytheauthor/i

  module_function

  # :poppler, :ghostscript or nil
  def extractor
    return :poppler if command?('pdftotext') && command?('pdfinfo')
    return :ghostscript if command?('gs')

    nil
  end

  # { path => Info, or nil when the PDF could not be read }
  def read_all(paths, tool = extractor)
    queue = Queue.new
    paths.each { |path| queue << path }
    queue.close
    results = {}
    lock = Mutex.new
    Array.new([WORKERS, paths.size].min) do
      Thread.new do
        while (path = queue.pop)
          info = read(path, tool)
          lock.synchronize { results[path] = info }
        end
      end
    end.each(&:join)
    results
  end

  def read(path, tool = extractor)
    return nil unless File.size?(path)

    path = File.expand_path(path)
    text, pages = tool == :poppler ? poppler(path) : ghostscript(path)
    pages && pages.positive? ? Info.new(text.to_s, pages) : nil
  end

  # Volume numbers in the PMLR header or footer. There can be more than one when
  # a corrected header has been stamped over the original.
  # Spaces are dropped because some PDFs yield none between words.
  def header_volumes(text)
    lines = text.lines.map { |line| line.gsub(/[[:space:]]+/, '') }.reject(&:empty?)
    volumes = lines.first(HEADER_LINES).flat_map { |line| line.scan(HEADER_RE).flatten }
    if lines.any? { |line| line.match?(FOOTER_COPYRIGHT_RE) }
      volumes += lines.flat_map { |line| line.scan(FOOTER_RE).flatten }
    end
    volumes.map(&:to_i).uniq
  end

  # Number of pages in a BibTeX pages value; nil if it is not a numeric range.
  def page_count(pages)
    m = pages.to_s.delete('{}').strip.match(/\A(\d+)(?:\s*[-\u2013\u2014]+\s*(\d+))?\z/)
    return nil unless m

    first = m[1].to_i
    last = (m[2] || m[1]).to_i
    last >= first ? last - first + 1 : nil
  end

  def poppler(path)
    text = capture('pdftotext', '-q', '-layout', '-f', '1', '-l', '1', '-enc', 'UTF-8', path, '-')
    [text, capture('pdfinfo', path)[/^Pages:\s*(\d+)/, 1]&.to_i]
  end

  def ghostscript(path)
    # -sstdout keeps messages about damaged files out of the page text.
    common = ['gs', '-q', '-dSAFER', '-dBATCH', '-dNOPAUSE', '-sstdout=%stderr']
    text = capture(*common, '-dFirstPage=1', '-dLastPage=1', '-sDEVICE=txtwrite', '-sOutputFile=-', path)
    count = capture('gs', '-q', '-dSAFER', '-dBATCH', '-dNODISPLAY', "--permit-file-read=#{path}", "-sPaperFile=#{path}",
                    '-c', '(PAGES=) print PaperFile (r) file runpdfbegin pdfpagecount = quit')
    [text, count[/PAGES=(\d+)/, 1]&.to_i]
  end

  # Standard output as UTF-8, or '' if the command failed to run or timed out.
  def capture(*command)
    Open3.popen3(*command) do |stdin, stdout, stderr, process|
      stdin.close
      drain = Thread.new { stderr.read }
      begin
        output = Timeout.timeout(TIMEOUT) { stdout.read }
        output.force_encoding('UTF-8').scrub
      rescue Timeout::Error
        Process.kill('KILL', process.pid)
        ''
      ensure
        drain.join
      end
    end
  rescue SystemCallError
    ''
  end

  def command?(name)
    ENV['PATH'].to_s.split(File::PATH_SEPARATOR).any? do |dir|
      path = File.join(dir, name)
      File.file?(path) && File.executable?(path)
    end
  end
end
