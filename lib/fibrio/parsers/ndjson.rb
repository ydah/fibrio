# frozen_string_literal: true

require 'json'

module Fibrio
  module Parsers
    class NDJSON < Base
      # @yield [record]
      def run(&emit)
        line_number = 0

        while (line = @source.next_line)
          line_number += 1
          next if line.strip.empty?

          begin
            emit.call(::JSON.parse(line))
          rescue ::JSON::ParserError => e
            raise ParseError.new("invalid JSON on line #{line_number}: #{e.message}", position: @source.position)
          end
        end
      end
    end
  end
end
