# frozen_string_literal: true

require 'stringio'

RSpec.describe Fibrio::Parsers::CSV do
  def parse(input, **options)
    records = []
    source = Fibrio::Source.build(StringIO.new(input), chunk_size: 5)
    described_class.new(source, **options).run { |record| records << record }
    records
  end

  it 'yields hashes by default using the header row' do
    input = "id,name\n1,Ada\n2,Matz\n"

    expect(parse(input)).to eq([{ 'id' => '1', 'name' => 'Ada' }, { 'id' => '2', 'name' => 'Matz' }])
  end

  it 'yields arrays when headers are disabled' do
    expect(parse("1,Ada\n2,Matz", headers: false)).to eq([%w[1 Ada], %w[2 Matz]])
  end

  it 'handles quoted fields, quoted commas, and escaped quotes' do
    input = "id,note\n1,\"hello, world\"\n2,\"he said \"\"yes\"\"\"\n"

    expect(parse(input)).to eq(
      [
        { 'id' => '1', 'note' => 'hello, world' },
        { 'id' => '2', 'note' => 'he said "yes"' }
      ]
    )
  end

  it 'handles quoted newlines as part of a logical record' do
    input = "id,note\n1,\"multi\nline\"\n2,single\n"

    expect(parse(input)).to eq(
      [
        { 'id' => '1', 'note' => "multi\nline" },
        { 'id' => '2', 'note' => 'single' }
      ]
    )
  end

  it 'raises when a row does not match header field count' do
    expect { parse("id,name\n1\n") }.to raise_error(Fibrio::ParseError, /field count mismatch/)
  end

  it 'raises when a quote is still unterminated at EOF' do
    expect { parse("id,note\n1,\"multi\nline\n") }.to raise_error(
      Fibrio::ParseError,
      /unterminated quoted CSV field starting on line 2/
    )
  end
end
