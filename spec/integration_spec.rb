# frozen_string_literal: true

RSpec.describe 'Fibrio integration' do
  it 'parses thousands of JSON records end-to-end' do
    input = "[#{1.upto(2_000).map { |id| %({"id":#{id},"active":#{id.even?}}) }.join(',')}]"

    Fibrio.open(input, format: :json) do |stream|
      active_ids = stream.each.lazy.select { |record| record['active'] }.take(3).map { |record| record['id'] }.force

      expect(active_ids).to eq([2, 4, 6])
    end
  end

  it 'parses thousands of NDJSON records end-to-end' do
    input = 1.upto(2_000).map { |id| %({"id":#{id}}) }.join("\n")

    Fibrio.open(input, format: :ndjson) do |stream|
      expect(stream.each.lazy.drop(1_997).map { |record| record['id'] }.first(3)).to eq([1_998, 1_999, 2_000])
    end
  end

  it 'parses thousands of CSV records end-to-end' do
    rows = 1.upto(2_000).map { |id| "#{id},name-#{id}" }
    input = "id,name\n#{rows.join("\n")}"

    Fibrio.open(input, format: :csv) do |stream|
      expect(stream.each.lazy.drop(1_999).first).to eq({ 'id' => '2000', 'name' => 'name-2000' })
    end
  end

  it 'does not read a large JSON input completely when lazy only needs the first records' do
    input = "[#{1.upto(50_000).to_a.join(',')}]"
    source = Fibrio::Source.build(StringIO.new(input), chunk_size: 16)
    parser = Fibrio::Parsers::JSON.new(source)
    stream = Fibrio::Stream.new(parser)

    expect(stream.each.lazy.first(5)).to eq([1, 2, 3, 4, 5])
    expect(source.bytes_read).to be < input.bytesize / 10
  end
end
