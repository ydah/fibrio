# frozen_string_literal: true

require 'stringio'
require 'tempfile'

RSpec.describe Fibrio::Source do
  it 'peeks and consumes across chunk boundaries' do
    source = described_class.build(StringIO.new('abcdef'), chunk_size: 2)

    expect(source.peek_char).to eq('a')
    expect(source.peek_char).to eq('a')
    expect(6.times.map { source.next_char }).to eq(%w[a b c d e f])
    expect(source.next_char).to be_nil
  end

  it 'handles multibyte characters across chunk boundaries' do
    source = described_class.build(StringIO.new('aあb'), chunk_size: 2)

    expect(3.times.map { source.next_char }).to eq(%w[a あ b])
    expect(source.position).to eq('aあb'.bytesize)
  end

  it 'returns lines without newlines and keeps the final unterminated line' do
    source = described_class.build(StringIO.new("one\ntwo\r\nthree"), chunk_size: 3)

    expect([source.next_line, source.next_line, source.next_line, source.next_line]).to eq(
      ['one', 'two', 'three', nil]
    )
  end

  it 'does not keep the full consumed input in the buffer' do
    source = described_class.build(StringIO.new('a' * 10_000), chunk_size: 16)

    source.next_char until source.eof?

    buffer = source.instance_variable_get(:@buffer)
    expect(buffer.bytesize).to be < 512
  end

  it 'reports eof immediately for empty input' do
    source = described_class.build(StringIO.new(''))

    expect(source.eof?).to be(true)
  end

  it 'builds from an existing file path' do
    Tempfile.create('fibrio') do |file|
      file.write('from-file')
      file.close

      source = described_class.build(file.path)
      expect(source.next_line).to eq('from-file')
      source.close
    end
  end

  it 'treats a non-path string as data' do
    source = described_class.build('inline')

    expect(6.times.map { source.next_char }.join).to eq('inline')
  end

  it 'raises ParseError for invalid UTF-8 input' do
    source = described_class.build(StringIO.new("\xFF".b))

    expect { source.peek_char }.to raise_error(Fibrio::ParseError, /invalid UTF-8 input/)
  end
end
