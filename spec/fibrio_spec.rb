# frozen_string_literal: true

require 'stringio'
require 'tempfile'

RSpec.describe Fibrio do
  it 'opens JSON streams' do
    described_class.open('[1,2]', format: :json) do |stream|
      expect(stream.each.to_a).to eq([1, 2])
    end
  end

  it 'opens JSON streams from object-contained arrays by path' do
    described_class.open('{"payload":{"records":[1,2]}}', format: :json, path: %w[payload records]) do |stream|
      expect(stream.each.to_a).to eq([1, 2])
    end
  end

  it 'opens NDJSON streams' do
    described_class.open(%({"id":1}\n{"id":2}\n), format: :ndjson) do |stream|
      expect(stream.each.to_a).to eq([{ 'id' => 1 }, { 'id' => 2 }])
    end
  end

  it 'opens CSV streams' do
    described_class.open("id,name\n1,Ada\n", format: :csv) do |stream|
      expect(stream.each.to_a).to eq([{ 'id' => '1', 'name' => 'Ada' }])
    end
  end

  it 'closes owned string sources after block form' do
    stream = nil

    described_class.open('[1]', format: :json) do |opened_stream|
      stream = opened_stream
    end

    expect(stream.each.to_a).to eq([])
  end

  it 'raises UnknownFormatError for unsupported formats' do
    expect { described_class.open('x', format: :xml) }.to raise_error(Fibrio::UnknownFormatError)
  end

  it 'closes an owned file source in block form' do
    file = Tempfile.new('fibrio')
    file.write('[1]')
    file.close

    described_class.open(file.path, format: :json) do |stream|
      expect(stream.each.to_a).to eq([1])
    end

    source = Fibrio::Source.build(file.path)
    source.close
    expect(source.instance_variable_get(:@io)).to be_closed
  ensure
    file&.unlink
  end

  it 'closes provided IO objects after block form' do
    io = StringIO.new('[1]')

    described_class.open(io, format: :json) do |stream|
      expect(stream.each.to_a).to eq([1])
    end

    expect(io).to be_closed
  end
end
