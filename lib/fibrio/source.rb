# frozen_string_literal: true

require 'stringio'

module Fibrio
  class Source
    CHUNK_SIZE = 64 * 1024

    attr_reader :position, :bytes_read, :next_char_calls

    # @param input [String, IO, StringIO]
    # @param chunk_size [Integer]
    # @return [Source]
    def self.build(input, chunk_size: CHUNK_SIZE)
      case input
      when IO, StringIO
        new(input, owns_io: true, chunk_size: chunk_size)
      when String
        build_from_string(input, chunk_size: chunk_size)
      else
        raise ArgumentError, "unsupported input: #{input.class}"
      end
    end

    def self.build_from_string(input, chunk_size:)
      if File.exist?(input)
        io = File.open(input, 'rb')
        new(io, owns_io: true, chunk_size: chunk_size)
      else
        new(StringIO.new(input.b), owns_io: true, chunk_size: chunk_size)
      end
    end
    private_class_method :build_from_string

    # @param io [IO, StringIO]
    # @param owns_io [Boolean]
    # @param chunk_size [Integer]
    def initialize(io, owns_io:, chunk_size: CHUNK_SIZE)
      @io = io
      @owns_io = owns_io
      @chunk_size = chunk_size
      @buffer = +''.b
      @pos = 0
      @eof = false
      @position = 0
      @bytes_read = 0
      @next_char_calls = 0
    end

    # @return [String, nil] next UTF-8 character without consuming it
    def peek_char
      ensure_buffer(1)
      first_byte = @buffer.getbyte(@pos)
      return nil unless first_byte

      char_length = utf8_char_length(first_byte)
      ensure_buffer(char_length)
      char_bytes = @buffer.byteslice(@pos, char_length)
      source_error('input ended in the middle of a UTF-8 character') if char_bytes.bytesize < char_length

      decode_utf8(char_bytes)
    end

    # @return [String, nil] next UTF-8 character and advances the source
    def next_char
      char = peek_char
      return nil unless char

      @pos += char.bytesize
      @position += char.bytesize
      @next_char_calls += 1
      compact_buffer
      char
    end

    # @return [String, nil] next line without trailing newline
    def next_line
      loop do
        newline_index = @buffer.index("\n".b, @pos)
        return consume_line(newline_index) if newline_index
        return consume_remaining_line if @eof

        ensure_buffer(@buffer.bytesize - @pos + 1)
      end
    end

    # @return [Boolean]
    def eof?
      ensure_buffer(1)
      @buffer.getbyte(@pos).nil?
    end

    # @return [void]
    def close
      @io.close if @owns_io && @io.respond_to?(:closed?) && !@io.closed?
    end

    private

    def ensure_buffer(minimum_remaining)
      compact_buffer

      while !@eof && remaining_bytes < minimum_remaining
        chunk = @io.read(@chunk_size)
        if chunk.nil? || chunk.empty?
          @eof = true
        else
          binary_chunk = chunk.b
          @bytes_read += binary_chunk.bytesize
          @buffer << binary_chunk
        end
      end
    end

    def remaining_bytes
      @buffer.bytesize - @pos
    end

    def compact_buffer
      return unless @pos.positive?
      return if @pos <= @chunk_size && @pos < @buffer.bytesize

      @buffer = @buffer.byteslice(@pos, remaining_bytes) || +''.b
      @pos = 0
    end

    def consume_line(newline_index)
      line_bytes = @buffer.byteslice(@pos, newline_index - @pos) || +''.b
      bytes_consumed = newline_index - @pos + 1
      @pos = newline_index + 1
      @position += bytes_consumed
      compact_buffer
      decode_line(line_bytes)
    end

    def consume_remaining_line
      return nil if @pos >= @buffer.bytesize

      line_bytes = @buffer.byteslice(@pos, remaining_bytes) || +''.b
      @position += line_bytes.bytesize
      @pos = @buffer.bytesize
      compact_buffer
      decode_line(line_bytes)
    end

    def decode_line(line_bytes)
      line_bytes = line_bytes.byteslice(0, line_bytes.bytesize - 1) if line_bytes.end_with?("\r".b)
      decode_utf8(line_bytes)
    end

    def decode_utf8(bytes)
      value = bytes.dup.force_encoding(Encoding::UTF_8)
      return value if value.valid_encoding?

      source_error('invalid UTF-8 input')
    end

    def utf8_char_length(first_byte)
      return 1 if first_byte < 0x80
      return 2 if (first_byte & 0b1110_0000) == 0b1100_0000
      return 3 if (first_byte & 0b1111_0000) == 0b1110_0000
      return 4 if (first_byte & 0b1111_1000) == 0b1111_0000

      source_error('invalid UTF-8 input')
    end

    def source_error(message)
      raise ParseError.new(message, position: @position)
    end
  end
end
