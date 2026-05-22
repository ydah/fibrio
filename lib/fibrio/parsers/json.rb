# frozen_string_literal: true

module Fibrio
  module Parsers
    class JSON < Base
      HEX_DIGITS = /\A[0-9a-fA-F]\z/
      NUMBER_START = /\A[-0-9]\z/

      # @yield [record]
      def run(&)
        path = normalized_path
        return run_path(path, &) if path

        parse_root_array(&)
        ensure_end_of_input
      end

      private

      def parse_root_array(&)
        skip_whitespace
        first_char = @source.next_char
        unless first_char == '['
          parse_error('JSON input must be a top-level array, or pass path: for an object-contained array')
        end

        skip_whitespace
        if @source.peek_char == ']'
          @source.next_char
          return
        end

        parse_top_level_records(&)
      end

      def run_path(path, &)
        if path.empty?
          parse_root_array(&)
          ensure_end_of_input
          return
        end

        skip_whitespace
        found = parse_object_path(path, &)
        parse_error("JSON path #{path.inspect} was not found") unless found

        ensure_end_of_input
      end

      def parse_top_level_records(&emit)
        loop do
          emit.call(parse_value)
          skip_whitespace

          case @source.next_char
          when ','
            skip_whitespace
            parse_error("expected JSON value after ','") if @source.peek_char == ']'
          when ']'
            break
          else
            parse_error("expected ',' or ']'")
          end
        end
      end

      def parse_object_path(path, &emit)
        expect_char('{')
        found = false
        skip_whitespace
        return false if consume_if('}')

        loop do
          key = parse_object_key
          skip_whitespace
          expect_char(':')
          found = parse_matching_path_value(path, key, found, &emit)
          skip_whitespace

          case @source.next_char
          when ','
            skip_whitespace
            parse_error("expected object key after ','") if @source.peek_char == '}'
          when '}'
            return found
          else
            parse_error("expected ',' or '}'")
          end
        end
      end

      def parse_matching_path_value(path, key, found, &)
        if !found && key == path.first
          parse_path_value(path.drop(1), &)
        else
          skip_value
          found
        end
      end

      def parse_path_value(remaining_path, &)
        if remaining_path.empty?
          parse_streaming_array(&)
          return true
        end

        parse_error('expected object while following JSON path') unless @source.peek_char == '{'

        parse_object_path(remaining_path, &)
      end

      def parse_streaming_array(&)
        expect_char('[')
        skip_whitespace
        return if consume_if(']')

        parse_top_level_records(&)
      end

      def parse_value
        skip_whitespace

        case (char = @source.peek_char)
        when '{'
          parse_object
        when '['
          parse_inner_array
        when '"'
          parse_string
        when 't', 'f'
          parse_boolean
        when 'n'
          parse_null
        when NUMBER_START
          parse_number
        when nil
          parse_error('unexpected end of input')
        else
          parse_error("unexpected character #{char.inspect}")
        end
      end

      def parse_object
        expect_char('{')
        object = {}
        skip_whitespace
        return object if consume_if('}')

        loop do
          key = parse_object_key
          skip_whitespace
          expect_char(':')
          object[key] = parse_value
          skip_whitespace

          case @source.next_char
          when ','
            skip_whitespace
            parse_error("expected object key after ','") if @source.peek_char == '}'
          when '}'
            return object
          else
            parse_error("expected ',' or '}'")
          end
        end
      end

      def parse_object_key
        parse_error('expected object key string') unless @source.peek_char == '"'

        parse_string
      end

      def parse_inner_array
        expect_char('[')
        values = []
        skip_whitespace
        return values if consume_if(']')

        loop do
          values << parse_value
          skip_whitespace

          case @source.next_char
          when ','
            skip_whitespace
            parse_error("expected array value after ','") if @source.peek_char == ']'
          when ']'
            return values
          else
            parse_error("expected ',' or ']'")
          end
        end
      end

      def parse_string
        expect_char('"')
        result = +''

        loop do
          char = @source.next_char
          parse_error('unterminated string') unless char

          case char
          when '"'
            return result
          when '\\'
            result << parse_escape
          else
            parse_error('unescaped control character in string') if char.ord < 0x20

            result << char
          end
        end
      end

      def parse_escape
        case (char = @source.next_char)
        when '"', '\\', '/'
          char
        when 'b'
          "\b"
        when 'f'
          "\f"
        when 'n'
          "\n"
        when 'r'
          "\r"
        when 't'
          "\t"
        when 'u'
          parse_unicode_escape
        else
          parse_error('invalid escape sequence')
        end
      end

      def parse_unicode_escape
        codepoint = read_hex_codepoint
        return parse_surrogate_pair(codepoint) if high_surrogate?(codepoint)

        parse_error('unexpected low surrogate escape') if low_surrogate?(codepoint)

        codepoint.chr(Encoding::UTF_8)
      end

      def parse_surrogate_pair(high)
        parse_error('expected low surrogate escape') unless @source.next_char == '\\' && @source.next_char == 'u'

        low = read_hex_codepoint
        parse_error('expected low surrogate escape') unless low_surrogate?(low)

        (((high - 0xD800) * 0x400) + (low - 0xDC00) + 0x10000).chr(Encoding::UTF_8)
      end

      def read_hex_codepoint
        digits = +''
        4.times do
          char = @source.next_char
          parse_error('invalid unicode escape') unless char&.match?(HEX_DIGITS)

          digits << char
        end
        digits.to_i(16)
      end

      def parse_number
        number = +''
        number << consume_if('-').to_s
        parse_integer_part(number)
        parse_fraction_part(number)
        parse_exponent_part(number)

        number.include?('.') || number.match?(/[eE]/) ? Float(number) : Integer(number, 10)
      rescue ArgumentError
        parse_error('invalid number')
      end

      def parse_integer_part(number)
        char = @source.peek_char
        parse_error('invalid number') unless digit?(char)

        if char == '0'
          number << @source.next_char
          parse_error('invalid leading zero in number') if digit?(@source.peek_char)
          return
        end

        number << @source.next_char while digit?(@source.peek_char)
      end

      def parse_fraction_part(number)
        return unless @source.peek_char == '.'

        number << @source.next_char
        parse_error('invalid fractional number') unless digit?(@source.peek_char)

        number << @source.next_char while digit?(@source.peek_char)
      end

      def parse_exponent_part(number)
        return unless %w[e E].include?(@source.peek_char)

        number << @source.next_char
        number << @source.next_char if %w[+ -].include?(@source.peek_char)
        parse_error('invalid exponent') unless digit?(@source.peek_char)

        number << @source.next_char while digit?(@source.peek_char)
      end

      def parse_boolean
        return consume_expected_literal('true', true) if @source.peek_char == 't'
        return consume_expected_literal('false', false) if @source.peek_char == 'f'

        parse_error('invalid boolean')
      end

      def parse_null
        consume_expected_literal('null', nil)
      end

      def skip_value
        skip_whitespace

        case (char = @source.peek_char)
        when '{'
          skip_object
        when '['
          skip_array
        when '"'
          parse_string
        when 't', 'f'
          parse_boolean
        when 'n'
          parse_null
        when NUMBER_START
          parse_number
        when nil
          parse_error('unexpected end of input')
        else
          parse_error("unexpected character #{char.inspect}")
        end

        nil
      end

      def skip_object
        expect_char('{')
        skip_whitespace
        return if consume_if('}')

        loop do
          parse_object_key
          skip_whitespace
          expect_char(':')
          skip_value
          skip_whitespace

          case @source.next_char
          when ','
            skip_whitespace
            parse_error("expected object key after ','") if @source.peek_char == '}'
          when '}'
            return
          else
            parse_error("expected ',' or '}'")
          end
        end
      end

      def skip_array
        expect_char('[')
        skip_whitespace
        return if consume_if(']')

        loop do
          skip_value
          skip_whitespace

          case @source.next_char
          when ','
            skip_whitespace
            parse_error("expected array value after ','") if @source.peek_char == ']'
          when ']'
            return
          else
            parse_error("expected ',' or ']'")
          end
        end
      end

      def consume_expected_literal(literal, value)
        literal.each_char do |char|
          parse_error('invalid literal') unless @source.next_char == char
        end

        value
      end

      def expect_char(expected)
        actual = @source.next_char
        parse_error("expected #{expected.inspect}") unless actual == expected

        actual
      end

      def consume_if(expected)
        return unless @source.peek_char == expected

        @source.next_char
      end

      def ensure_end_of_input
        skip_whitespace
        parse_error('unexpected trailing input') unless @source.eof?
      end

      def normalized_path
        return nil unless @options.key?(:path)

        raw_path = @options[:path]
        return nil if raw_path.nil?
        return [raw_path.to_s] if raw_path.is_a?(String) || raw_path.is_a?(Symbol)

        unless raw_path.respond_to?(:map)
          raise ArgumentError, 'JSON path must be a string, symbol, or array of strings/symbols'
        end

        raw_path.map(&:to_s)
      end

      def digit?(char)
        char&.between?('0', '9')
      end

      def high_surrogate?(codepoint)
        codepoint.between?(0xD800, 0xDBFF)
      end

      def low_surrogate?(codepoint)
        codepoint.between?(0xDC00, 0xDFFF)
      end
    end
  end
end
