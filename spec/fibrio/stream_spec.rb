# frozen_string_literal: true

require 'stringio'

class StreamSpecParser
  attr_reader :closed

  def initialize(records)
    @records = records
    @closed = false
  end

  def run(&)
    @records.each(&)
  end

  def close
    @closed = true
  end
end

RSpec.describe Fibrio::Stream do
  it 'iterates with a block' do
    stream = described_class.new(StreamSpecParser.new([1, 2, 3]))

    expect { |block| stream.each(&block) }.to yield_successive_args(1, 2, 3)
  end

  it 'returns an enumerator without a block' do
    stream = described_class.new(StreamSpecParser.new([1, 2, 3]))

    expect(stream.each.take(2)).to eq([1, 2])
  end

  it 'supports nil records without treating them as completion' do
    stream = described_class.new(StreamSpecParser.new([nil, 1]))

    expect(stream.each.to_a).to eq([nil, 1])
  end

  it 'closes the parser and stops future iteration' do
    parser = StreamSpecParser.new([1])
    stream = described_class.new(parser)

    stream.close

    expect(parser.closed).to be(true)
    expect(stream.each.to_a).to eq([])
  end

  it 'stops reading after lazy first has enough records' do
    input = "[#{(1..1000).to_a.join(',')}]"
    source = Fibrio::Source.build(StringIO.new(input), chunk_size: 8)
    parser = Fibrio::Parsers::JSON.new(source)
    stream = described_class.new(parser)

    expect(stream.each.lazy.first(3)).to eq([1, 2, 3])
    expect(source.next_char_calls).to be < input.length / 2
  end

  it 'propagates parser errors' do
    input = '[1,]'
    source = Fibrio::Source.build(StringIO.new(input))
    parser = Fibrio::Parsers::JSON.new(source)
    stream = described_class.new(parser)

    expect { stream.each.to_a }.to raise_error(Fibrio::ParseError)
  end
end
