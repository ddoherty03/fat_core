# frozen_string_literal: true

require 'bigdecimal'
require 'fat_core/patches'
require 'did_you_mean/levenshtein'
require 'active_support/core_ext/regexp'
require_relative 'numeric'

module FatCore
  module String
    UPPERS = ('A'..'Z').to_a
    REGEXP_META_CHARACTERS = "\\$()*+.<>?[]^{|}".chars.freeze

    # @group Transforming
    # :section: Transforming

    # Remove leading and trailing white space and compress internal runs of
    # white space to a single space.
    #
    # @example
    #   '  hello   world\n  '.clean #=> 'hello world'
    #
    # @return [String]
    def clean
      strip.squeeze(' ')
    end

    # Convert to a lower-case symbol with all hyphens and white space
    # converted to a single '_' and all non-alphanumerics deleted, such that
    # the string will work as an unquoted Symbol.
    #
    # @example
    #   "Hello World" -> :hello_world
    #   "Hello*+World" -> :helloworld
    #   "jack-in-the-box" -> :jack_in_the_box
    #
    # @return [Symbol] self converted to a Symbol
    def as_sym
      clean
        .gsub(/\s+/, '_')
        .tr('-', '_')
        .gsub(/[^_A-Za-z0-9]/, '')
        .downcase.to_sym
    end

    def as_str
      self
    end

    # Return a string wrapped to `width` characters with lines following the
    # first indented by `hang` characters.
    #
    # @return [String] self wrapped
    def wrap(width = 70, hang = 0)
      result = ::String.new
      first_line = true
      first_word_on_line = true
      line_width_so_far = 0
      words = split(' ')
      words.each do |w|
        w = (::String.new(' ') * hang) + w if !first_line && first_word_on_line
        w = ::String.new(' ') + w unless first_word_on_line
        result << w
        first_word_on_line = false
        line_width_so_far += 1 + w.length
        next if line_width_so_far < width

        result << "\n"
        line_width_so_far = 0
        first_line = false
        first_word_on_line = true
      end
      result.strip
    end

    # Return self with special TeX characters replaced with control-sequences
    # that output the literal value of the special characters instead.  It
    # handles _, $, &, %, #, {, }, \, ^, ~, <, and >.
    #
    # @example
    #   '$100 & 20#'.tex_quote #=> '\\$100 \\& 20\\#'
    #
    # @return [String] self quoted
    def tex_quote
      r = dup
      r = r.gsub(/[{]/, 'XzXzXobXzXzX')
      r = r.gsub(/[}]/, 'XzXzXcbXzXzX')
      r = r.gsub("\\", '\textbackslash{}')
      r = r.gsub("^", '\textasciicircum{}')
      r = r.gsub("~", '\textasciitilde{}')
      r = r.gsub("|", '\textbar{}')
      r = r.gsub("<", '\textless{}')
      r = r.gsub(">", '\textgreater{}')
      r = r.gsub(/([_$&%#])/) { |m| "\\#{m}" }
      r = r.gsub('XzXzXobXzXzX', '\\{')
      r.gsub('XzXzXcbXzXzX', '\\}')
    end

    # Rather than truncate a String to make it fit a given length, this method
    # removes characters from the middle of the string to make it fit the
    # given size.  This is often preferable to truncating at the end or
    # beginning of a String because the most important information is often at
    # the start or end of a String.  By default the missing middle is
    # indicated by a single '~' character, but you can set it to any string,
    # even the empty string with the `ellipsis:` parameter.
    def gut(max_size, ellipsis: '~', squeeze: nil)
      return self if size <= max_size

      s =
        if squeeze
          tr(squeeze, '')
        else
          self
        end
      chars_to_cut = (s.size - max_size) + ellipsis.size
      chars_to_keep = s.size - chars_to_cut
      start_chars = chars_to_keep / 2 + (chars_to_keep.odd? ? 1 : 0)
      end_chars = chars_to_keep - start_chars
      s[0..start_chars - 1] + ellipsis + s[-end_chars..-1]
    end

    # Return self capitalized according to the conventions for capitalizing
    # titles of books or articles. Tries to follow the rules of the University
    # of Chicago's *A Manual of Style*, Section 7.123, except to the extent that
    # doing so requires knowing the parts of speech of words in the title. Also
    # tries to use sensible capitalization for things such as postal address
    # abbreviations, like P.O Box, Ave., Cir., etc. Considers all-consonant
    # words of 3 or more characters as acronyms to be kept all uppercase, e.g.,
    # ddt => DDT, and words that are all uppercase in the input are kept that
    # way, e.g. IBM stays IBM. Thus, if the source string is all uppercase, you
    # should lowercase the whole string before using #entitle, otherwise is will
    # not have the intended effect.
    #
    # @example 'now is the time for all good men' #=> 'Now Is the Time for All
    #   Good Men' 'how in the world does IBM do it?'.entitle #=> "How in the
    #   World Does IBM Do It?" 'how in the world does ibm do it?'.entitle #=>
    #   "How in the World Does Ibm Do It?" 'ne by nw'.entitle #=> 'NE by NW' 'my
    #   life: a narcissistic tale' => 'My Life: A Narcissistic Tale'
    #
    # @return [String]
    def entitle
      little_words = %w[
        a
        an
        the
        and
        but
        or
        nor
        at
        for
        in
        on
        of
        as
        by
        to
      ]
      preserve_acronyms = !all_upper?
      newwords = []
      capitalize_next = false
      words = split(/\s+/)
      last_k = words.size - 1
      words.each_with_index do |w, k|
        first = k.zero?
        last = (k == last_k)
        if %r{c/o}i.match?(w)
          # Care of
          newwords.push('c/o')
        elsif /^p\.?o\.?$/i.match?(w)
          # Post office
          newwords.push('P.O.')
        elsif /^[0-9]+(st|nd|rd|th)$/i.match?(w)
          # Ordinals
          newwords.push(w.downcase)
        elsif /^(cr|dr|st|rd|ave|pk|cir)$/i.match?(w)
          # Common abbrs to capitalize
          newwords.push(w.capitalize)
        elsif /^(us|ne|se|rr)$/i.match?(w)
          # Common 2-letter abbrs to upcase
          newwords.push(w.upcase)
        elsif /^[0-9].*$/i.match?(w)
          # Other runs starting with numbers,
          # like 3-A
          newwords.push(w.upcase)
        elsif /^(N|S|E|W|NE|NW|SE|SW)$/i.match?(w)
          # Compass directions all caps
          newwords.push(w.upcase)
        elsif little_words.include?(w.downcase)
          # Only capitalize at beginning or end
          newwords.push(first || last ? w.capitalize : w.downcase)
        elsif w =~ /^[^aeiouy]*$/i && w.size > 2
          # All consonants and at least 3 chars, probably abbr
          newwords.push(w.upcase)
        elsif w =~ /[0-9]/ && w =~ /^[A-Z0-9]+\z/ && w.size <= 5 && preserve_acronyms
          # All uppercase and numbers, keep as is
          newwords.push(w)
        elsif w =~ /^(\w+)-(\w+)$/i
          # Hyphenated double word
          newwords.push($1.capitalize + '-' + $2.capitalize)
        elsif capitalize_next
          # Last word ended with a ':'
          newwords.push(w.capitalize)
          capitalize_next = false
        else
          # All else
          newwords.push(w.capitalize)
        end
        # Capitalize following a ':'
        capitalize_next = true if /:\s*\z/.match?(newwords.last)
      end
      newwords.join(' ')
    end

    # @group Matching
    # :section: Matching

    # Return the Levenshtein distance between self and another string.
    # Distances above 10 return 11, preserving the existing ceiling.
    # Swapping adjacent characters counts as two edits.
    #
    # @param other [#to_s] string to compute self's distance from
    # @return [Integer] the distance between self and other
    def distance(other)
      [DidYouMean::Levenshtein.distance(self, other.to_s), 11].min
    end

    # Return the matched portion of self, with fuzzy-match punctuation normalized,
    # if self matches `matcher` using the following rules:
    #
    # 1. Remove leading and trailing whitespace in the subject and matcher and
    #    collapse internal whitespace to a single space.
    # 2. In ordinary fuzzy matching, treat periods and commas between non-space
    #    characters as word separators.  Otherwise ignore periods and commas.
    #    Ignore apostrophes and asterisks, so the matcher need not reproduce
    #    those punctuation characters exactly.
    # 3. Escape regular-expression metacharacters in an ordinary matcher.  A
    #    matcher enclosed in '/' characters is instead treated as a regular
    #    expression and matched against the original, unnormalized subject.
    # 4. Treat internal ':stuff' or ' :stuff' in an ordinary matcher as the
    #    equivalent of /\bstuff.*/, that is, match a word beginning with stuff.
    # 5. Treat internal 'stuff: ' as the equivalent of /stuff\b.*/, that is,
    #    require stuff to end at a word boundary and then match anything after it.
    # 6. A colon with no spaces around it belongs to the following component, so
    #    'some:stuff' requires 'some' followed somewhere by a word beginning with
    #    'stuff', i.e. /some.*\bstuff/i.
    # 7. Treat a leading ':' as anchoring the match to the beginning of the
    #    normalized subject.
    # 8. Treat a trailing ':' as anchoring the match to the end of the normalized
    #    subject.
    # 9. Require each component of an ordinary matcher to match some part of the
    #    subject, in order.
    # 10. Ignore case in both fuzzy and regular-expression matching.
    #
    # @example
    #   "St. Luke's Hospital".fuzzy_match('st lukes') #=> 'St Lukes'
    #   "St. Luke's Hospital".fuzzy_match('luk:hosp') #=> 'Lukes Hosp'
    #   "St. Luke's Hospital".fuzzy_match('st:spital') #=> nil
    #   "St. Luke's Hospital".fuzzy_match('st spital') #=> 'St Lukes Hospital'
    #   "St. Luke's Hospital".fuzzy_match('st:laks') #=> nil
    #   "St. Luke's Hospital".fuzzy_match(':lukes') #=> nil
    #   "St. Luke's Hospital".fuzzy_match('lukes:hospital:') #=> 'Lukes Hospital'
    #   "Amazon.com".fuzzy_match('Amazon.com') #=> 'Amazon com'
    #   "Price is $12.50".fuzzy_match('/\$12\.50/') #=> '$12.50'
    #
    # @param matcher [String] fuzzy matcher, or a regular expression enclosed in /
    # @return [String] the portion of the subject that matched
    # @return [nil] if the subject did not match
    def fuzzy_match(matcher)
      subject = matcher.match?(%r{\A/.*/\z}) ? self : fuzzy_match_clean(self)
      match = matcher.fuzzy_regexp.match(subject)
      match[0] if match
    end

    # Compile self as a fuzzy matcher. Ordinary patterns match normalized
    # subjects (see #fuzzy_match); slash-wrapped regexes match original text.
    # @return [Regexp]
    def fuzzy_regexp
      if match?(%r{\A/.*/\z})
        Regexp.new(self[1...-1], Regexp::IGNORECASE)
      else
        Regexp.new(fuzzy_match_regexp(fuzzy_match_clean(self)), Regexp::IGNORECASE)
      end
    end

    # Return the exact regex used when self is passed to #matches_with.
    # Explicit regex modifiers are preserved; fuzzy regexes operate on
    # punctuation/whitespace-normalized subjects, not the original text.
    # @example
    #   'st:lukes'.matcher_regexp #=> /st.*\\blukes/i
    # @return [Regexp]
    def matcher_regexp
      match?(%r{^\s*/}) ? as_regexp : fuzzy_regexp
    end

    # Test whether self matches the `matcher` treating `matcher` as a
    # case-insensitive regular expression if it is of the form '/.../' or as a
    # string to #fuzzy_match against otherwise.
    #
    # @param matcher [String] regexp if looks like /.../; #fuzzy_match pattern otherwise
    # @return [nil] if no match
    # @return [String] the matched portion of self, with punctuation stripped in
    #   case of #fuzzy_match
    # @see #fuzzy_match #fuzzy_match for the specifics of string matching
    # @see #as_regexp #as_regexp for conversion of `matcher` to regular expression
    def matches_with(matcher)
      return if matcher.nil?

      subject = matcher.match?(%r{^\s*/}) ? self : fuzzy_match_clean(self)
      match = matcher.matcher_regexp.match(subject)
      match[0] if match
    end

    # Convert a string of the form '/.../Iixm' to a regular
    # expression. However, make the regular expression case-insensitive by
    # default and extend the modifier syntax to allow '/I' to indicate
    # case-sensitive.  Without the surrounding '/', quote any Regexp
    # metacharacters in the string and return a Regexp that matches the string
    # literally, but still make the Regexp case insensitive.
    #
    # @example
    #   '/Hello/'.as_regexp #=> /Hello/i
    #   '/Hello/I'.as_regexp #=> /Hello/
    #   'Hello'.as_regexp #=> /Hello/i
    #   'Hello\b'.as_regexp #=> /Hello\\b/i
    #
    # @return [Regexp]
    def as_regexp
      if self =~ %r{^\s*/([^/]*)/([Iixm]*)\s*$}
        body = $1
        opts = $2
        flags = Regexp::IGNORECASE
        unless opts.blank?
          flags = 0 if opts.include?('I')
          flags |= Regexp::IGNORECASE if opts.include?('i')
          flags |= Regexp::EXTENDED if opts.include?('x')
          flags |= Regexp::MULTILINE if opts.include?('m')
        end
        flags = nil if flags.zero?
        Regexp.new(body, flags)
      else
        Regexp.new(Regexp.quote(self), Regexp::IGNORECASE)
      end
    end

    # @group Numbers
    # :section: Numbers

    # Return whether self is convertible into a valid number.
    #
    # @example
    #   '6465321'.number?        #=> true
    #   '6465321.271828'.number? #=> true
    #   '76 trombones'           #=> false
    #   '2.77e7'                 #=> true
    #   '+12_534'                #=> true
    #
    # @return [Boolean] does self represent a valid number
    def number?
      Float(self)
      true
    rescue ArgumentError
      false
    end

    # If the string is a valid number, return a string that adds grouping commas
    # to the whole number part; otherwise, return self.  Round the number to the
    # given number places after the decimal if places is positive; round to the
    # left of the decimal if places is negative.  Pad with zeroes on the right
    # for positive places, on the left for negative places.
    #
    # @example
    #   'hello'.commas             #=> 'hello'
    #   '+4654656.33e66'.commas    #=> '+4,654,656.33e66'
    #   '6789345612.14'.commas(-5) #=> '6,789,350,000'
    #   '6543.14'.commas(5)        #=> '6,543.14000'
    #
    # @return [String] self if not a valid number
    # @return [String] commified number as a String
    def commas(places = nil)
      numeric_re = /\A([-+])?([\d_]*)((\.)?([\d_]*))?([eE][+-]?[\d_]+)?\z/
      return self unless clean&.match?(numeric_re)

      to_f.commas(places)
    end

    private

    def fuzzy_match_regexp(matcher)
      start_anchor = matcher.start_with?(':')
      end_anchor = matcher.end_with?(':')
      matcher = matcher.delete_prefix(':') if start_anchor
      matcher = matcher.delete_suffix(':') if end_anchor
      parts = matcher.split(/(:\s+|:|\s+)/)
      regexp_string = parts.map { |part|
        case part
        when /\A:\s+\z/
          "\\b.*"
        when ':'
          ".*\\b"
        when /\A\s+\z/
          '.*'
        else
          Regexp.escape(part)
        end
      }.join
      regexp_string = "\\A#{regexp_string}" if start_anchor
      regexp_string = "#{regexp_string}\\z" if end_anchor
      regexp_string
    end

    def fuzzy_match_clean(string)
      string
        .clean
        .gsub(/(?<=\S)[.,](?=\S)/, ' ')
        .gsub(/[.,*']/, '')
        .clean
    end

    def upper?
      UPPERS.include?(self[0])
    end

    # Return true if all the letters in self are upper case
    def all_upper?
      tr('^A-Za-z', '').split('').all? { |c| ('A'..'Z').to_a.include? c }
    end

    module ClassMethods
      # @group Generating
      # :section: Generating

      # Return a random string composed of all lower-case letters of length
      # `size`
      def random(size = 8)
        ('a'..'z').cycle.take(size).shuffle.join
      end
    end

    # @private
    def self.included(base)
      base.extend(ClassMethods)
    end
  end
end

class String
  include FatCore::String
  # @!parse include FatCore::String
  # @!parse extend FatCore::String::ClassMethods
end

module StringPred
  refine String do
    # This is a kludgy version of #pred (Ruby does define it for a good
    # reason, namely there is no unique string for which x.pred.succ == x).
    # Still, for my Range extensions, it helps to have this limited version to
    # produce a usable #pred for the #gaps method.
    def pred
      str = clean
      return "9" if str.length == 1 && str[0] == 'A'
      return "Z" if str.length == 1 && str[0] == 'a'
      return "a" if str.length == 1 && str[0] == '0'
      return "" if str.empty?

      unless str.match?(/\A[A-Za-z0-9]+\z/)
        raise NoMethodError, "undefined method :pred for \"#{self}\":String"
      end

      case str[-1]
      when 'A'
        str[0..-2].pred + 'Z'
      when 'a'
        str[0..-2].pred + 'z'
      when '0'
        str[0..-2].pred + '9'
      else
        str[0..-2] + (str[-1].ord - 1).chr
      end
    end
  end
end
