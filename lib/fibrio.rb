# frozen_string_literal: true

require_relative 'fibrio/version'
require_relative 'fibrio/errors'
require_relative 'fibrio/source'
require_relative 'fibrio/parsers/base'
require_relative 'fibrio/parsers/json'
require_relative 'fibrio/parsers/ndjson'
require_relative 'fibrio/parsers/csv'
require_relative 'fibrio/stream'

module Fibrio
  FORMAT_PARSERS = {
    json: Parsers::JSON,
    ndjson: Parsers::NDJSON,
    csv: Parsers::CSV
  }.freeze

  # @param input [String, IO]
  # @param format [Symbol]
  # @param options [Hash]
  # @return [Stream]
  def self.open(input, format:, **options)
    source = Source.build(input)
    parser = parser_for(format).new(source, **options)
    stream = Stream.new(parser)

    return stream unless block_given?

    begin
      yield stream
    ensure
      stream.close
    end
  end

  # @param format [Symbol]
  # @return [Class]
  def self.parser_for(format)
    FORMAT_PARSERS.fetch(format.to_sym)
  rescue KeyError
    raise UnknownFormatError, "unknown format: #{format.inspect}"
  end
end
