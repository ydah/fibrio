# frozen_string_literal: true

RSpec.describe Fibrio::ParseError do
  it 'includes the byte position when provided' do
    error = described_class.new('bad input', position: 12)

    expect(error.position).to eq(12)
    expect(error.message).to eq('bad input (at byte 12)')
  end
end
