require 'rubygems'
require 'bibtex'
require 'yaml'
require 'csv'
require 'facets'

require 'latex/decode'
require 'latex/decode/version'
require 'latex/decode/compatibility'
require 'latex/decode/base'

require 'latex/decode/accents'
require 'latex/decode/diacritics'
require 'latex/decode/maths'
require 'latex/decode/punctuation'
require 'latex/decode/symbols'
require 'latex/decode/greek'

require "active_support/inflector"

require 'fileutils'
require 'pandoc-ruby'
require_relative 'bibtex_keys'
require_relative 'yaml_date_anchors'
require_relative 'abstract_grouping_braces'


PandocRuby.pandoc_path = '/usr/local/bin/pandoc'
class String
  def is_i?
    /\A[-+]?\d+\z/ === self
  end
end

module MLResearch
  class MalformedAuthorError < StandardError; end

  def self.basedir
    # Get base of directory containing `papersite` repo by going three
    # steps up from where this file is located
    File.dirname(__FILE__).split('/')[0..-3].join('/')
  end 
  def self.procdir
    self.basedir + '/'
  end
  def self.bibdir
    self.procdir + '/papersite/db/'
  end
  def self.url
    'https://proceedings.mlr.press'
  end
  def self.tracking_id
    'UA-92432422-1'
  end
  def self.github
    'mlresearch'
  end
  def self.twitter
    'MLResearchPress'
  end
  def self.markdown
    'kramdown'
  end
  def self.publisher
    'Proceedings of Machine Learning Research'
  end
  def self.email
    ''
  end

  SERIES_EDITORS_FILE = File.expand_path('../../series_editors.yml', __FILE__)

  def self.series_editors_for_date(date, volume=nil)
    return [] unless File.exist?(SERIES_EDITORS_FILE)
    editors = YAML.load_file(SERIES_EDITORS_FILE) || []
    editors.select do |ed|
      if volume && (ed.key?('start_volume') || ed.key?('end_volume'))
        sv = ed['start_volume'] ? ed['start_volume'].to_i : 0
        ev = ed['end_volume']   ? ed['end_volume'].to_i   : Float::INFINITY
        volume.to_i >= sv && volume.to_i <= ev
      else
        start_date = ed['start'] ? Date.parse(ed['start'].to_s) : Date.new(1970, 1, 1)
        end_date   = ed['end']   ? Date.parse(ed['end'].to_s)   : nil
        date >= start_date && (end_date.nil? || date <= end_date)
      end
    end.sort_by { |ed| [ed['family'].to_s.downcase, ed['given'].to_s.downcase] }
  end

  PARAGRAPH_BREAK_RE = /(?<!\\)\\par(?:\{\}|(?![a-zA-Z]))|\n(?:[ \t]*\n)+/
  PROSE_PARAGRAPH_FIELDS = %w[abstract note].freeze

  # Fold single line wraps to spaces while preserving paragraph breaks
  # (blank lines or \par) as "\n\n".
  def self.fold_paragraphs(text)
    s = text.to_s.gsub(/\r\n?/, "\n")
    s.split(PARAGRAPH_BREAK_RE).map do |para|
      para.gsub(/\n\s*/, ' ').gsub(/\A[ \t]+|[ \t]+\z/, '')
    end.reject(&:empty?).join("\n\n")
  end

  # Fold all line breaks and following indentation to a single space, matching
  # bibtex-ruby's default strip: true lexer behavior on LF inputs.
  def self.fold_line_wraps(text)
    text.to_s.gsub(/\r\n?/, "\n").gsub(/\n\s*/, ' ')
  end

  def self.detex(string_in)
    # Returning up to second end character is to deal with new line
    string = string_in.dup
    raise "Cannot process empty or frozen string" if string_in.nil? || string_in.to_s.strip == '' || string_in.frozen?
    return string unless string.respond_to?(:to_s)
    string = string.is_a?(String) ? string.dup : string.to_s
    string.force_encoding("utf-8")
    string = fold_line_wraps(string)
    LaTeX::Decode::Base.normalize(string)
    LaTeX::Decode::Accents.decode!(string)
    LaTeX::Decode::Diacritics.decode!(string)
    LaTeX::Decode::Punctuation.decode!(string)
    LaTeX::Decode::Symbols.decode!(string)
    LaTeX::Decode::Greek.decode!(string)
    
    LaTeX::Decode::Base.strip_braces(string)

    LaTeX.normalize_C(string)
    # Need to deal with different encodings. Map to utf-8
  end

    def self.detex_abstract(string, key=nil)
    # Returning up to second end character is to deal with new line
    return string unless string.respond_to?(:to_s)
    string = string.is_a?(String) ? string.dup : string.to_s
    string.force_encoding("utf-8")
    
    # Check for Unicode characters
    unicode_chars = string.scan(/[^\x00-\x7F]/)
    if !unicode_chars.empty?
      key_info = key ? " in entry '#{key}'" : ""
      raise "ERROR: Abstract contains Unicode characters#{key_info}: #{unicode_chars.uniq.join(', ')}. Please replace these with LaTeX commands."
    end
    
    # First normalize paragraphs and decode basic LaTeX elements
    string = fold_paragraphs(string)
    LaTeX::Decode::Base.normalize(string)
    LaTeX::Decode::Accents.decode!(string)
    LaTeX::Decode::Diacritics.decode!(string)
    LaTeX::Decode::Punctuation.decode!(string)
    #LaTeX::Decode::Symbols.decode!(string)
    #LaTeX::Decode::Greek.decode!(string)
    # Don't strip every brace: math such as $x^{2}$ must survive. CIP-000F
    # unwraps leftover grouping braces outside math after accent decode.
    LaTeX.normalize_C(string)
    AbstractGroupingBraces.unwrap(string)
  end

  def self.detex_tex_title(string)
    # Returning up to second end character is to deal with new line
    return string unless string.respond_to?(:to_s)
    string = string.is_a?(String) ? string.dup : string.to_s
    string.force_encoding("utf-8")
    string = fold_line_wraps(string)
    LaTeX::Decode::Base.normalize(string)
    LaTeX::Decode::Accents.decode!(string)
    LaTeX::Decode::Diacritics.decode!(string)
    LaTeX::Decode::Punctuation.decode!(string)
    LaTeX::Decode::Symbols.decode!(string)
    LaTeX::Decode::Greek.decode!(string)    
    LaTeX.normalize_C(string)
    # Need to deal with different encodings. Map to utf-8
  end
  #def self.detex_abstract(text)
  #  return PandocRuby.convert(text, {:from => :latex, :to => :markdown}, 'no-wrap')[0..-2]
  #end
  
  def self.bibtohash(obj)
    # Takes an bib file object and returns a cleaned up hash.
    # Params:
    # +obj+:: Object to clean up
    # +bib+:: +BibTeX+ object that contains strings etc
    # +errhandler+:: +Proc+ object that takes a pipe object as first and only param (may be nil)
    
    ha = obj.to_hash(:quotes=>'').stringify_keys!()
    ha.each do |k, v|
      next unless v.is_a?(String)

      ha[k] = PROSE_PARAGRAPH_FIELDS.include?(k) ? fold_paragraphs(v) : fold_line_wraps(v)
    end
    ha['layout'] = ha['bibtex_type'].to_s
    ha.tap { |hs| hs.delete('bibtex_type') }
    ha['series'] = "Proceedings of Machine Learning Research"
    ha['publisher'] = "PMLR"
    ha['issn'] = '2640-3498'
    ha['id'] = ha['bibtex_key'].to_s
    ha.tap { |hs| hs.delete('bibtex_key') }
    
    #ha['categories'] = Array.new(1)
    #ha['categories'][0] = ha['key']
    
    ha['month'] = ha['month_numeric'].to_i
    ha.tap { |hs| hs.delete('month_numeric') }
    
    ha.delete_if {|key, value| key[0..2] == "opt" }

    if ha.has_key?('abstract')
      if ha['abstract'] == ''
        ha.tap { |hs| hs.delete('abstract') }
      else
        ha['abstract'] = detex_abstract(ha['abstract'], ha['id'])
      end
    end
    if ha.has_key?('title')
      ha['tex_title'] = detex_tex_title(ha['title'])
      ha['title'] = detex(ha['title'])
    end
    if ha.has_key?('pages')
      pages = ha['pages'].split('-')
      puts "[VERBOSE] Pages: #{ha['pages']}" if defined?(verbose) && verbose
      pages[0] = pages[0].strip
      pages[-1] = pages[-1].strip
      if pages[0].is_i?
        ha['firstpage'] = pages[0].to_i
      else
        ha['firstpage'] = pages[0]
      end
      if pages[-1].is_i?
        ha['lastpage'] = pages[-1].to_i
      else
        ha['lastpage'] = pages[-1]
      end
      ha['page'] = ha['firstpage'].to_s + '-' + ha['lastpage'].to_s
      ha.tap { |hs| hs.delete('pages') }
    end
    if ha.has_key?('firstpage')
      ha['order'] = ha['firstpage'].to_i
    end
    
    published = ha['published']
    ha['cycles'] = false
    if ha.has_key?('sections')
      sections = ha['sections'].split('|')
      
      # Validate that there are multiple sections if sections are defined
      if sections.length <= 1
        raise "ERROR: Special sections are defined but only #{sections.length} section found. " +
              "This usually indicates incorrect use of the '|' delimiter. " +
              "If you have only one section, remove the 'sections' field entirely. " +
              "If you have multiple sections, ensure they are properly separated by '|' characters. " +
              "Current sections value: '#{ha['sections']}'"
      end
      
      hasections = Array.new(sections.length)
      section_dates = ha['published'].split('|')
      sections.each.with_index do |section, index|
        name_title = section.split('=')
        if(section_dates.length==hasections.length)
          date = Date.parse section_dates[index]
          hasections[index] = {'name' => name_title[0], 'title' => name_title[-1], 'published' => date}
          ha['cycles']= true
        else
          hasections[index] = {'name' => name_title[0], 'title' => name_title[-1]}
        end
      end
      ha['sections'] = hasections
    end
    
    if ha.has_key?('editor')
      ha['bibtex_editor'] = ha['editor']
      editor = splitauthors(ha, obj, type=:editor, verbose=false)
      ha.tap { |hs| hs.delete('editor') }
      ha['editor'] = editor
    end
    
    if ha.has_key?('author')
      ha['bibtex_author'] = ha['author']
      author = splitauthors(ha, obj, type=:author, verbose=false)
      ha.tap { |hs| hs.delete('author') }
      ha['author'] = author
    end
    if ha.has_key?('published')
      ha['published'] = Date.parse ha['published']
    else
      #ha['date'] = Date.parse "0000-00-00 00:00:00"
    end
    if ha.has_key?('firstpublished')
      ha['firstpublished'] = Date.parse ha['firstpublished']
    else
      #ha['date'] = Date.parse "0000-00-00 00:00:00"
    end
    if ha.has_key?('start')
      ha['start'] = Date.parse ha['start']
    end
    if ha.has_key?('end')
      ha['end'] = Date.parse ha['end']
    end
    
    if verbose
      puts "[VERBOSE] Volume info: #{ha.inspect}"
    end
    if verbose
      puts "[VERBOSE] Published date: #{ha['published']}"
    end
    
    return ha
  end
  def self.yamltohash(obj)
  end
  def self.mindigit(str, num=2)
    str.gsub(/-[0-9]+/, '')
    while str.length < num
      str = '0' + str
    end
    return str
  end
  
  def self.filename(date, title)
    puts "[VERBOSE] Generating filename for title: #{title}" if defined?(verbose) && verbose
    f = date.to_s + '-' + title.to_s + '.md'
    return f
  end
  
  # Splits author or editor names into their constituent parts and formats them as a structured array
  # @param ha [Hash] The hash containing author/editor information
  # @param obj [Hash] The object containing parsed BibTeX entry data
  # @param type [Symbol] The type of names to process - either :author or :editor (default: :author)
  # @return [Array<Hash>] Array of hashes containing structured name parts:
  #   - given: Given/first names with LaTeX markup removed
  #   - family: Family/last names with LaTeX markup removed 
  #   - prefix: Name prefixes (e.g. "van", "de") if present, with LaTeX markup removed
  #   - suffix: Name suffixes (e.g. "Jr.", "III") if present, with LaTeX markup removed
  def self.splitauthors(ha, obj, type=:author, verbose=false)
    puts "[VERBOSE] Authors for entry #{obj[:id]}: #{obj[:author]}" if verbose
    a = Array.new(obj[type].length)
    obj[type].each.with_index(0) do |name, index|
      # Organisation names wrapped in braces (e.g. {The Consortium}) parse as
      # a name with nil/empty given — treat the whole thing as family name only.
      if name.given.nil? || name.given.to_s.strip.empty?
        begin
          family = detex(name.family)
        rescue => e
          raise "Error processing family name for entry #{obj[:id]}: The family name field is empty or invalid. Author field: '#{obj[:author]}'. Please check the bibtex entry."
        end
        a[index] = {'given' => '', 'family' => family}
      else
        begin
          given = detex(name.given)
        rescue => e
          raise "Error processing given name for entry #{obj[:id]}: The given name field is empty or invalid. Author field: '#{obj[:author]}'. Please check the bibtex entry."
        end
        begin
          family = detex(name.family)
        rescue => e
          raise "Error processing family name for entry #{obj[:id]}: The family name field is empty or invalid. Author field: '#{obj[:author]}'. Please check the bibtex entry."
        end
        a[index] = {'given' => given, 'family' => family}
      end
      puts "[VERBOSE] Name suffix: #{name.suffix}" if verbose && name.suffix
      puts "[VERBOSE] Name prefix: #{name.prefix}" if verbose && name.prefix
      
      # Add optional prefix if present
      if !name.prefix.nil?
        a[index]['prefix'] = detex(name.prefix)
      end
      
      # Add optional suffix if present
      if !name.suffix.nil?
        a[index]['suffix'] = detex(name.suffix)
      end
    end
    return a
  end
  
  def self.disambiguate_chars(count)
    div, mod = count.divmod(26)
    if div == 0
      return (mod + 97).chr
    else
      return disambiguate_chars(div-1) + (mod+97).chr
    end
  end
  # True when the parser found no usable first author, e.g. because a comma was
  # used in place of " and " and bibtex-ruby returned an empty name list.
  def self.malformed_author?(ha)
    first = ha['author'].is_a?(Array) ? ha['author'][0] : nil
    !first.is_a?(Hash) || first['family'].nil?
  end

  # Refuse the volume rather than leave papers out of it.
  def self.assert_authors!(papers)
    bad = papers.select { |ha| malformed_author?(ha) }
    return if bad.empty?

    listed = bad.map { |ha| "  '#{ha['id']}': #{ha['title']}" }.join("\n")
    raise MalformedAuthorError,
          "ERROR: Missing or malformed author field in #{bad.size} of #{papers.size} entries " \
          "(check that authors are separated by ' and '):\n#{listed}"
  end

  def self.extractpapers(bib_file, volume_no, volume_info, software_file=nil, video_file=nil, supp_file=nil, supp_name=nil, verbose=false, quiet=false, skip_pdf_check=false)
    # Extract paper info from bib file and put it into yaml files in _posts
    
    # Extract information about software links from a csv file.
    if software_file.nil?
      software_data = nil
    else
      software_data = Hash[*CSV.read(software_file).flatten]
    end

    # Extract information about video links from a csv file.
    if video_file.nil?
      video_data = nil
    else
      video_data = Hash[*CSV.read(video_file).flatten]
    end

    # Extract information about supplementary links from a csv file.
    if supp_file.nil?
      supp_data = nil
    else
      supp_data = Hash[*CSV.read(supp_file).flatten]
    end
    
    
    file = File.open(bib_file, "rb")
    # CRLF bibs otherwise leave a carriage return in every wrapped field.
    contents = file.read.gsub(/\r\n?/, "\n")

    BibTeXKeys.assert_valid_keys!(contents)

    bib = BibTeX.parse(contents, strip: false)
    parsed_keys = (bib['@inproceedings'] || []).map { |obj| obj.key.to_s }
    dropped = BibTeXKeys.dropped_keys(contents, parsed_keys)
    unless dropped.empty?
      listed = dropped.map { |k| "'#{k}'" }.join(', ')
      raise BibTeXKeys::InvalidKeyError,
            "ERROR: BibTeX parser dropped entries (invalid keys or quoting): #{listed}"
    end
    # do work on files ending in .rb in the desired directory
    ids = []
    processed = 0
    papers = bib['@inproceedings'].map do |obj|
      obj.replace(bib.q('@string'))
      obj.join
      bibtohash(obj)
    end
    # Before any PDF is moved or post is written.
    assert_authors!(papers)
    papers.each do |ha|
      if volume_info.has_key?('firstpublished')
        ha['date'] = volume_info['firstpublished']
      else
        ha['date'] = volume_info['published']
      end
      if volume_info['volume_type'] == 'Reissue'
        ha['note'] = "Reissued by PMLR on " + volume_info['published'].strftime('%d %B %Y') + '.'
      end
      published = ha['date']
      if ha.has_key?('section')
        if volume_info.has_key?('sections')
          volume_info['sections'].each_with_index do |item, index|
            if ha['section'] == item['name']
              if item.has_key?('published')
                published = item['published']
                ha['date'] = item['published']
                ha['number'] = index + 1
              end
            end
          end
        end
      end
      
      ha['address'] = volume_info['address']
      ha['publisher'] = 'PMLR'
      ha['container-title'] = volume_info['booktitle']
      ha['volume'] = volume_info['volume']
      ha['genre'] = 'inproceedings'
      ha['issued'] = {'date-parts' => [published.year, published.month, published.day]}

      count = 0
      # Fix up the filestubs
      if volume_info.has_key?('firstpublished')
        stubdate = volume_info['firstpublished']
      else
        stubdate = volume_info['published']
      end
      filestub = (ha['author'][0]['family'].downcase + stubdate.strftime('%y') + disambiguate_chars(count)).parameterize
      while ids.include? filestub
        count += 1
        filestub = (ha['author'][0]['family'].downcase + stubdate.strftime('%y') + disambiguate_chars(count)).parameterize
      end
      ids.push(filestub)
      if verbose
        puts "[VERBOSE] filestub: #{filestub}"
      end
      #puts ha['author'][0]['family'] + published.year.to_s.slice(-2,-1) + 'a'
      #puts ha['id']

      # True for volumes that didn't necessarily conform to original layout
      inc_layout = ([27..53] + [55..56] + [63..64]).include?(volume_no.to_i)
      # Move all pdfs to correct directory with correct filename
      if inc_layout
        ha['pdf'] = 'https://proceedings.mlr.press' + '/' + volume_info['volume_dir'] + '/' + ha['id'] + '.pdf'
      else
        if File.file?(ha['id'] + '.pdf')
          Dir.mkdir('assets') unless File.exist?('assets')
          Dir.mkdir('assets/' + filestub) unless File.exist?('assets/' + filestub)
          if not File.file?('assets/' + filestub + '/' + filestub + '.pdf')
            # Use git mv to preserve history and save bandwidth
            system("git mv '#{ha['id']}.pdf' 'assets/#{filestub}/#{filestub}.pdf'")
          end
        end
        if File.file?('assets/' + filestub + '/' + filestub + '.pdf')
          # TK This is the new approach of storing papers raw rather than gh-pages old approach below
          #ha['pdf'] = 'https://proceedings.mlr.press' + '/' + volume_info['volume_dir'] + '/assets/' + filestub + '/' + filestub + '.pdf'
          ha['pdf'] = 'https://raw.githubusercontent.com/mlresearch/' + volume_info['volume_dir'] + '/main/assets/' + filestub + '/' + filestub + '.pdf'
          
        else
          unless skip_pdf_check
            raise "PDF " + '/assets/' + filestub + '/' + filestub + '.pdf' + " file not present"
          else
            # When skipping PDF check, still set the PDF URL but warn about missing file
            ha['pdf'] = 'https://raw.githubusercontent.com/mlresearch/' + volume_info['volume_dir'] + '/main/assets/' + filestub + '/' + filestub + '.pdf'
            warn "[WARNING] PDF file not found for #{ha['id']} (filestub: #{filestub}), but continuing due to --skip-pdf-check flag" unless quiet
          end
        end
      end

      
      # Add software link if it is available.
      if not ha.has_key?('software') and not software_data.nil? and software_data.has_key?(ha['id'])
          ha['software'] = software_data[ha['id']]
      end
      # Add video link if it is available.
      if not ha.has_key?('video') and not video_data.nil? and video_data.has_key?(ha['id'])
          ha['video'] = video_data[ha['id']]
      end
      # Add supplementary link if it is available.
      if not ha.has_key?('supp') and not supp_data.nil? and supp_data.has_key?(ha['id'])
          ha['supp'] = supp_data[ha['id']]
      end
      
      # Move all supplementary files to relevant directory
      Dir.glob(ha['id'] +'-supp.*') do |supp_file|
        newfilename =  supp_file.gsub(ha['id'], filestub)
        Dir.mkdir('assets/' + filestub) unless File.exist?('assets/' + filestub)
        if not File.file?('assets/' + filestub + '/' + newfilename)
          # Use git mv to preserve history and save bandwidth
          system("git mv '#{supp_file}' 'assets/#{filestub}/#{newfilename}'")
        end
      end
      if ha.has_key?('supplementary')
        supple = ha['supplementary'].split(':')[-1]
      else
        supple = filestub + '-supp.pdf'
      end

      ha['extras'] = []
      # Link to all -supp files in directory
      if inc_layout # deal with non conformant volumes.
        ha['supplementary'] = 'https://proceedings.mlr.press' + '/' + volume_info['volume_dir'] + '/assets/' + supple
      else
        ha['extras'] = []
        Dir.glob('assets/' + filestub + '/' + filestub +'-supp.*') do |supp_file|
          # Dir.glob returns paths like assets/<id>/<id>-supp.pdf; do not prepend
          # another "assets/" or the URL becomes .../main/assets/assets/...
          #ha['extras'] += [{'label' => 'Supplementary ' + File.extname(supp_file)[1..-1].upcase, 'link' => 'https://proceedings.mlr.press' + '/' + volume_info['volume_dir'] + '/' + supp_file}]
          ha['extras'] += [{'label' => 'Supplementary ' + File.extname(supp_file)[1..-1].upcase, 'link' => 'https://raw.githubusercontent.com/mlresearch/' + volume_info['volume_dir'] + '/main/' + supp_file}]
          
        end
        # Add supp link if it is available.
        if not supp_data.nil? and supp_data.has_key?(ha['id'])
          if not ha.has_key?('extras')
            ha['extras'] = []
          end
          ha['extras'] += [{'label' => supp_name, 'link'=> supp_data[ha['id']]}]
        end
      end
      if ha.has_key?('other_files')
        ha['extras'] += [{'label' => "Other Files", 'link' => ha['other_files']}]
        ha.delete('other_files')
      end
        
        
      # If it's not in the bad layout then update key
      if not inc_layout
        ha['id'] = filestub
      end
      
      ya = ha.to_yaml(:ExplicitTypes => true)
      fname = filename(published, filestub)
      out = File.open('_posts/' + fname, 'w')
      out.puts ya
      out.puts "# Format based on Martin Fenner's citeproc: https://blog.front-matter.io/posts/citeproc-yaml-for-bibliographies/"
      out.puts "---"
      processed += 1
    end  
    puts "Processed #{processed} entries." unless quiet
  end

  def self.extractconfig()
    ha = YAML::load( File.open('_config.yml'))

    return ha
  end

    
  
  def self.bibextractconfig(bibfile, volume_no, volume_type, volume_prefix, verbose=false, quiet=false)
    # Extract information about the volume from the bib file, place in _config.yml
    file = File.open(bibfile, "rb")
    contents = file.read.gsub(/\r\n?/, "\n")
    reponame = volume_type[0].downcase + volume_no.to_s
    bib = BibTeX.parse(contents, strip: false)
    obj = bib['@proceedings'][0]
    obj.replace(bib.q('@string'))
    obj.join
    ha = bibtohash(obj)
    unless ha.has_key?('published') && ha['published']
      ha['published'] = Date.today
      warn "[WARNING] No published date found in BibTeX entry; using today's date: #{ha['published'].strftime('%Y-%m-%d')}" unless quiet
    end
    puts "[VERBOSE] Volume YAML hash: #{ha.inspect}" if verbose && !quiet
    puts "[VERBOSE] Published date: #{ha['published']}" if verbose && !quiet
    puts "[VERBOSE] Reference date: #{Date.parse('2021-07-02')}" if verbose && !quiet
    ha['title'] = "Proceedings of Machine Learning Research"
    # Display fields should not keep BibTeX protection braces (e.g. {AI}, {ICML}).
    booktitle = detex(ha['booktitle'])
    ha['booktitle'] = booktitle
    ha['description'] = booktitle
    if ha.has_key?('address')
      ha['description'] += "\n  Held in " + detex(ha['address'])
    end
    if ha.has_key?('start') and ha.has_key?('end')
      ha['description'] += " on "
      if ha['start'].year == ha['end'].year
        if ha['start'].month == ha['end'].month
          if ha['start'].day == ha['end'].day
            ha['description'] += "#{ha['end'].strftime('%d %B %Y')}"
            ha['date_str'] = "#{ha['end'].strftime('%d %b')}"
          else
            ha['description'] += "#{ha['start'].strftime('%d')}-#{ha['end'].strftime('%d %B %Y')}"
            ha['date_str'] = "#{ha['start'].strftime('%d')}--#{ha['end'].strftime('%d %b')}"
          end
        else
          ha['description'] += "#{ha['start'].strftime('%d %B')} to #{ha['end'].strftime('%d %B %Y')}"
          ha['date_str'] = "#{ha['start'].strftime('%d %b')}--#{ha['end'].strftime('%d %b')}"
        end
      else
        ha['description'] += "#{ha['start'].strftime('%d %B %Y')} to #{ha['end'].strftime('%d %B %Y')}"
        ha['date_str'] = "#{ha['start'].strftime('%d %b %Y')}--#{ha['end'].strftime('%d %b %Y')}"
      end
    end
    if(ha['cycles'])
      ha['description'] += "\n\nPublished in #{ha['sections'].length} Sections as " + volume_type + " " + volume_no.to_s + " by the Proceedings of Machine Learning Research.\n"
      ha['sections'].each.with_index(0) do |section, index|
        ha['description'] += "  #{section['title']} published on #{section['published'].strftime('%d %B %Y')}\n"
      end
    else
      ha['description'] += "\n\nPublished as " + volume_type + " " + volume_no.to_s + " by the Proceedings of Machine Learning Research on #{ha['published'].strftime('%d %B %Y')}." + "\n"
    end
    if ha.has_key?('editor')
      ha['description'] += "\nVolume Edited by:\n"
      for name in ha['editor']
        family = name['family']
        if name.has_key?("prefix")
          family = name['prefix'] + " " + family
        end
        if name.has_key?("suffix")
          family += " " + name['suffix']
        end
        ha['description'] += "  #{name['given']} #{family}\n"
      end
    end
    ha['description'] += "\nSeries Editors:\n"
    MLResearch.series_editors_for_date(ha['published'], ha['volume']).each do |ed|
      ha['description'] += "  #{ed['given']} #{ed['family']}\n"
    end
    ha['url'] = url
    ha['author'] = {'name' => 'PMLR'}
    ha['baseurl'] = '/' + reponame
    ha['twitter_username'] = twitter
    ha['github_username'] = 'mlresearch'
    ha['markdown'] = 'kramdown'
    ha['exclude'] = ['README.md', 'Gemfile', '.gitignore']
    ha['plugins'] = ['jekyll-feed', 'jekyll-seo-tag', 'jekyll-remote-theme']
    ha['remote_theme'] = 'mlresearch/jekyll-theme'
    ha['style'] = 'pmlr'
    ha['permalink'] = '/:title.html'
    ha['ghub'] = {'edit' => true, 'repository' => reponame}
    if not ha.has_key?('name')
      ha['name'] = booktitle
    end
    ha['display'] = {'copy_button' => {'bibtex' => true, 'endnote' => true, 'apa' => true}}
    if ha.has_key?('comments')
      if ha['comments'].downcase == 'yes' or ha['comments'].downcase == 'true'
        ha['display']['comments'] = true
      else
        ha['display']['comments'] = false
      end
    else
      ha['display']['comments'] = false
    end

    #reponame = ha['shortname'].to_s.downcase + ha['year'].to_s
    #system "jekyll new " + self.procdir + reponame
    #File.delete(*Dir.glob(self.procdir + reponame + '/_posts/*.markdown'))
    # Add details to _config.yml file
    ha['volume_type'] = volume_type

    # Add the prefix if it's a reissue or some other sub-series
    ha['volume_dir'] = volume_prefix.downcase + volume_no.to_s
    if not ha['volume_type'] == 'Volume'
      ha['volume'] = ha['volume_dir'].upcase
    else
      ha['volume'] = volume_no.to_s
    end
    ha['email'] = email
    address = detex(ha['address'])
    # For cross-year volumes (e.g. combined workshops), store endpoints only —
    # enumerating every day would invent a continuous multi-month conference.
    # Dup dates so Psych does not emit YAML &N/*N anchors (shared Date objects).
    conference_dates = YamlDateAnchors.conference_dates(ha['start'], ha['end'])
    ha['conference'] = {'name' => ha['name'], 'url' => ha['conference_url'], 'location' => address, 'dates'=>conference_dates}
    ha.tap { |hs| hs.delete('address') }
    ha.tap { |hs| hs.delete('conference_url') }
    ha.tap { |hs| hs.delete('name') }
    
    ha['analytics'] = {'google' => {'tracking_id' => self.tracking_id}}

    # Controls whether any links are switched off.
    ha['link_visibility'] = {'openreview' => true, 'pdf' => true, 'supplementary' => true, 'software' => true, 'video' => true, 'arxiv' => true, 'doi' => true, 'website' => true}
    ha['orig_bibfile'] = bibfile

    # At the end, print a summary unless quiet
    unless quiet
      paper_count = if ha['sections'].is_a?(Array)
        ha['sections'].map { |s| s['papers'] ? s['papers'].size : 0 }.sum
      else
        # Fallback: count @inproceedings in the bib file
        begin
          bib = BibTeX.parse(File.read(bibfile))
          bib['@inproceedings'].size
        rescue
          'unknown'
        end
      end
      puts "Volume #{ha['volume']}: #{ha['title']}, #{paper_count} papers, published #{ha['published'].strftime('%Y-%m-%d')}"
    end

    return ha
  end
  def self.write_volume_files(ha)
    write_config(ha)
    write_index(ha)
    write_readme(ha)
    write_gemfile(ha)
  end  
  def self.write_config(ha)
    ya = ha.to_yaml(:ExplicitTypes => true)

    out = File.open('_config.yml', 'w')    
    out.puts ya
    out.puts "# Site settings"
    out.puts "# Original source:  " + ha['orig_bibfile']
  end
  def self.write_index(ha)
    ind = {'layout' => 'home'}
    indtxt = ind.to_yaml(:ExplicityTypes => true)
    out = File.open('index.html', 'w')
    out.puts indtxt
    out.puts "---"
  end
  def self.write_gemfile(ha)
  
    out = File.open('Gemfile', 'w')
    # frozen_string_literal: true
    out.puts 'source "https://rubygems.org"'
    out.puts
    out.puts 'git_source(:github) {|repo_name| "https://github.com/#{repo_name}" }'
    out.puts
    out.puts 'gem \'jekyll\''
    out.puts
    out.puts 'group :jekyll_plugins do'
    # Pin >= 228 so Bundler does not resolve github-pages 222 (liquid 4.0.3),
    # which crashes on Ruby 3.2+ with undefined method `tainted?`.
    # Unpinned jekyll-include-cache otherwise prefers 0.3.1 and forces that downgrade.
    out.puts '  gem \'github-pages\', \'>= 228\''
    out.puts '  gem \'jekyll-remote-theme\''
    out.puts '  gem \'jekyll-include-cache\''
    out.puts '  gem \'webrick\'' # bug means that webrick dependency is not loaded
    out.puts 'end'
    out.puts
    out.puts '# gem "rails"'
    out.puts
  end
  def self.write_readme(ha)

    out = File.open('README.md', 'w')
    readme = ''
    readme += "\n\nPublished as " + ha['volume_type'] + " " + ha['volume'] + " by the Proceedings of Machine Learning Research on #{ha['published'].strftime('%d %B %Y')}." + "\n"
    
    if ha.has_key?('editor')
      readme += "\nVolume Edited by:\n"
      for name in ha['editor']
        family = name['family']
        if name.has_key?("prefix")
          family = name['prefix'] + " " + family
        end
        if name.has_key?("suffix")
          family += " " + name['suffix']
        end
        readme += "  * #{name['given']} #{family}\n"
      end
    end
    readme += "\nSeries Editors:\n"
    MLResearch.series_editors_for_date(ha['published'], ha['volume']).each do |ed|
      readme += "  * #{ed['given']} #{ed['family']}\n"
    end
    out.puts '# PMLR ' + ha['volume']
    out.puts
    out.puts 'To suggest fixes to this volume please make a pull request containing the changes requested and a justification for the changes.'
    out.puts 
    out.puts 'To edit the details of this conference work edit the [_config.yml](./_config.yml) file and submit a pull request.'
    out.puts
    out.puts 'To make changes to the individual paper details, edit the associated paper file in the [./_posts](./_posts) subdirectory.'
    out.puts
    out.puts 'Note: BibTeX (`.bib`) files are not tracked in this repository. They are preserved in git history but are not part of the rendered output. To correct a citation, edit the corresponding file in `_posts/` instead.'
    out.puts
    out.puts 'For details of how to publish in PMLR please check https://proceedings.mlr.press/faq.html'
    out.puts
    out.puts 'For details of what is required to submit a proceedings please check https://proceedings.mlr.press/spec.html'
    out.puts
    out.puts readme
    
  end

  # Cleanup and validation functions for branch separation
  def self.validate_branch_separation(volume_dir, verbose=false, quiet=false)
    # Validate that PDFs are not in gh-pages branch
    pdf_files = Dir.glob("**/*.pdf")
    if pdf_files.any?
      warn "[WARNING] Found PDF files in gh-pages branch: #{pdf_files.join(', ')}" unless quiet
      return false
    end
    
    # Validate that Jekyll files are not in main branch (when on main)
    current_branch = `git branch --show-current`.strip
    if current_branch == 'main'
      jekyll_files = ['_posts', '_config.yml', 'Gemfile', 'index.html']
      jekyll_files.each do |file|
        if File.exist?(file)
          warn "[WARNING] Found Jekyll file '#{file}' in main branch" unless quiet
          return false
        end
      end
    end
    
    puts "[INFO] Branch separation validation passed" if verbose && !quiet
    return true
  end

  def self.cleanup_orphaned_files(volume_dir, verbose=false, quiet=false)
    # Find orphaned files that don't belong in current branch
    current_branch = `git branch --show-current`.strip
    cleaned_files = []
    
    if current_branch == 'gh-pages'
      # Remove any PDF files from gh-pages
      pdf_files = Dir.glob("**/*.pdf")
      pdf_files.each do |file|
        if File.exist?(file)
          system("git rm '#{file}'")
          cleaned_files << file
          puts "[CLEANUP] Removed PDF file: #{file}" if verbose && !quiet
        end
      end
    elsif current_branch == 'main'
      # Remove Jekyll files from main
      jekyll_files = ['_posts', '_config.yml', 'Gemfile', 'index.html']
      jekyll_files.each do |file|
        if File.exist?(file)
          system("git rm -r '#{file}'")
          cleaned_files << file
          puts "[CLEANUP] Removed Jekyll file: #{file}" if verbose && !quiet
        end
      end
    end
    
    if cleaned_files.any?
      puts "[INFO] Cleaned up #{cleaned_files.length} orphaned files" unless quiet
    else
      puts "[INFO] No orphaned files found" if verbose && !quiet
    end
    
    return cleaned_files
  end

  def self.diagnostic_report(volume_dir, verbose=false, quiet=false)
    puts "\n=== DIAGNOSTIC REPORT FOR #{volume_dir.upcase} ===" unless quiet
    puts "Current directory: #{Dir.pwd}" if verbose && !quiet
    puts "Current branch: #{`git branch --show-current`.strip}" unless quiet
    
    # File counts
    pdf_count = Dir.glob("**/*.pdf").length
    post_count = Dir.glob("_posts/*.md").length if File.exist?('_posts')
    asset_count = Dir.glob("assets/**/*").length if File.exist?('assets')
    
    puts "PDF files: #{pdf_count}" unless quiet
    puts "Post files: #{post_count || 0}" unless quiet
    puts "Asset files: #{asset_count || 0}" unless quiet
    
    # Branch validation
    validation_passed = validate_branch_separation(volume_dir, verbose, quiet)
    puts "Branch separation: #{validation_passed ? 'PASS' : 'FAIL'}" unless quiet
    
    # Git status
    puts "\nGit status:" unless quiet
    system("git status --porcelain") unless quiet
    
    puts "=== END DIAGNOSTIC REPORT ===\n" unless quiet
  end
end

