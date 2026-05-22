# frozen_string_literal: true

require 'stringio'

RSpec.describe Fibrio::Parsers::NDJSON do
  def parse(input)
    records = []
    source = Fibrio::Source.build(StringIO.new(input), chunk_size: 5)
    described_class.new(source).run { |record| records << record }
    records
  end

  it 'parses multiple non-empty lines' do
    input = %({"id":1}\n\n{"id":2}\n{"id":3})

    expect(parse(input)).to eq([{ 'id' => 1 }, { 'id' => 2 }, { 'id' => 3 }])
  end

  it 'includes the line number for invalid JSON' do
    input = %({"id":1}\n{"id":}\n)

    expect { parse(input) }.to raise_error(Fibrio::ParseError, /line 2/)
  end
end
