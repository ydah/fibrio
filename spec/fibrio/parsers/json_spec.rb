# frozen_string_literal: true

require 'stringio'

RSpec.describe Fibrio::Parsers::JSON do
  def parse(input, **options)
    records = []
    source = Fibrio::Source.build(StringIO.new(input), chunk_size: 4)
    described_class.new(source, **options).run { |record| records << record }
    records
  end

  it 'parses an empty top-level array' do
    expect(parse('[]')).to eq([])
  end

  it 'parses scalar records' do
    expect(parse('[1,2,3]')).to eq([1, 2, 3])
  end

  it 'parses nested objects and arrays as complete records' do
    input = %([{"id":1,"tags":["a","b"],"meta":{"active":true}}, null, false])

    expect(parse(input)).to eq(
      [
        { 'id' => 1, 'tags' => %w[a b], 'meta' => { 'active' => true } },
        nil,
        false
      ]
    )
  end

  it 'parses escaped and unicode strings' do
    input = %(["quote: \\" slash: \\\\ line: \\n unicode: \\u3042 emoji: \\uD83D\\uDE00"])

    expect(parse(input)).to eq(["quote: \" slash: \\ line: \n unicode: あ emoji: 😀"])
  end

  it 'parses integer, decimal, and exponent numbers' do
    expect(parse('[-12,3.5,6e2,-7.25E-1]')).to eq([-12, 3.5, 600.0, -0.725])
  end

  it 'raises ParseError for missing closing bracket' do
    expect { parse('[1,2') }.to raise_error(Fibrio::ParseError, /expected ',' or '\]'/)
  end

  it 'raises ParseError for trailing commas' do
    expect { parse('[1,]') }.to raise_error(Fibrio::ParseError, /expected JSON value after ','/)
  end

  it 'raises a scoped message for top-level objects' do
    expect { parse(%({"id":1})) }.to raise_error(
      Fibrio::ParseError,
      /top-level array, or pass path:/
    )
  end

  it 'streams an array inside a top-level object by path' do
    input = %({"meta":{"total":2},"items":[{"id":1},{"id":2}],"tail":{"ignored":true}})

    expect(parse(input, path: ['items'])).to eq([{ 'id' => 1 }, { 'id' => 2 }])
  end

  it 'streams an array inside nested objects by path' do
    input = %({"data":{"items":[1,2,3]},"items":[9]})

    expect(parse(input, path: %i[data items])).to eq([1, 2, 3])
  end

  it 'raises when a JSON path is missing' do
    expect { parse(%({"data":{"records":[]}}), path: %w[data items]) }.to raise_error(
      Fibrio::ParseError,
      /JSON path \["data", "items"\] was not found/
    )
  end

  it 'raises when a JSON path target is not an array' do
    expect { parse(%({"items":{"id":1}}), path: ['items']) }.to raise_error(
      Fibrio::ParseError,
      /expected "\["/
    )
  end
end
