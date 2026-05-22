# frozen_string_literal: true

module Fibrio
  module Parsers
    class Base
      WHITESPACE = [' ', "\t", "\n", "\r"].freeze

      # @param source [Source]
      # @param options [Hash]
      def initialize(source, **options)
        @source = source
        @options = options
      end

      # @yield [record]
      def run
        raise NotImplementedError
      end

      # @return [void]
      def close
        @source.close
      end

      private

      def skip_whitespace
        @source.next_char while WHITESPACE.include?(@source.peek_char)
      end

      def parse_error(message)
        raise ParseError.new(message, position: @source.position)
      end
    end
  end
end
