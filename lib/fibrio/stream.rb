# frozen_string_literal: true

module Fibrio
  class Stream
    include Enumerable

    # @param parser [Parsers::Base]
    def initialize(parser)
      @parser = parser
      @fiber = Fiber.new do
        @parser.run { |record| Fiber.yield(record) }
        nil
      end
      @done = false
    end

    # @yield [record]
    # @return [Enumerator, nil]
    def each
      return enum_for(:each) unless block_given?

      until @done
        record = @fiber.resume
        if record.nil? && !@fiber.alive?
          @done = true
        else
          yield record
        end
      end
    end

    # @return [void]
    def close
      @done = true
      @parser.close
    end
  end
end
