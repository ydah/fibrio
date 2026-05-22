# frozen_string_literal: true

module Fibrio
  module Parsers
    class CSV < Base
      # @yield [record]
      def run(&emit)
        headers = nil
        headers_enabled = @options.fetch(:headers, true)
        line_number = 0

        while (record = next_csv_record(line_number))
          line, start_line_number, line_number = record
          fields = split_csv_line(line, line_number: start_line_number)

          if headers_enabled && headers.nil?
            headers = fields
            next
          end

          validate_field_count(headers, fields, line_number) if headers
          emit.call(headers ? headers.zip(fields).to_h : fields)
        end
      end

      private

      def next_csv_record(previous_line_number)
        line = @source.next_line
        return unless line

        start_line_number = previous_line_number + 1
        current_line_number = start_line_number
        record = +line

        until complete_csv_record?(record)
          line = @source.next_line
          raise_unclosed_quote(start_line_number) unless line

          current_line_number += 1
          record << "\n" << line
        end

        [record, start_line_number, current_line_number]
      end

      def complete_csv_record?(record)
        in_quotes = false
        at_field_start = true
        index = 0

        while index < record.length
          char = record[index]

          if in_quotes
            in_quotes, index = advance_quoted_record_state(record, index)
          else
            in_quotes, at_field_start = advance_unquoted_record_state(char, at_field_start)
            index += 1
          end
        end

        !in_quotes
      end

      def advance_quoted_record_state(record, index)
        return [true, index + 1] unless record[index] == '"'
        return [true, index + 2] if record[index + 1] == '"'

        [false, index + 1]
      end

      def advance_unquoted_record_state(char, at_field_start)
        case char
        when ','
          [false, true]
        when '"'
          [at_field_start, false]
        else
          [false, false]
        end
      end

      def split_csv_line(line, line_number:)
        fields = []
        field = +''
        in_quotes = false
        index = 0

        while index < line.length
          line[index]

          if in_quotes
            index = consume_quoted_char(line, index, field)
            in_quotes = false if index.is_a?(Array)
            index = index.first if index.is_a?(Array)
          else
            in_quotes, index, field = consume_unquoted_char(line, index, field, fields)
          end
        end

        raise_unclosed_quote(line_number) if in_quotes

        fields << field
      end

      def consume_quoted_char(line, index, field)
        char = line[index]

        if char == '"'
          return [index + 1] unless line[index + 1] == '"'

          field << '"'
          return index + 2
        end

        field << char
        index + 1
      end

      def consume_unquoted_char(line, index, field, fields)
        char = line[index]

        case char
        when ','
          fields << field
          [false, index + 1, +'']
        when '"'
          parse_error('unexpected quote in CSV line') unless field.empty?

          [true, index + 1, field]
        else
          field << char
          [false, index + 1, field]
        end
      end

      def validate_field_count(headers, fields, line_number)
        return if headers.length == fields.length

        raise ParseError,
              "CSV field count mismatch on line #{line_number}: expected #{headers.length}, got #{fields.length}"
      end

      def raise_unclosed_quote(line_number)
        raise ParseError,
              "unterminated quoted CSV field starting on line #{line_number}"
      end
    end
  end
end
