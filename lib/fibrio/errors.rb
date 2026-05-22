# frozen_string_literal: true

module Fibrio
  class Error < StandardError; end
  class UnknownFormatError < Error; end

  class ParseError < Error
    attr_reader :position

    # @param message [String]
    # @param position [Integer, nil] byte offset in the input
    def initialize(message, position: nil)
      @position = position
      super(position ? "#{message} (at byte #{position})" : message)
    end
  end
end
