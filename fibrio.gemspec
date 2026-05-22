# frozen_string_literal: true

require_relative 'lib/fibrio/version'

Gem::Specification.new do |spec|
  spec.name = 'fibrio'
  spec.version = Fibrio::VERSION
  spec.authors = ['Yudai Takada']
  spec.email = ['t.yudai92@gmail.com']

  spec.summary = 'Fiber-backed streaming parsers for JSON arrays, NDJSON, and CSV.'
  spec.description = 'Fibrio parses large JSON array, NDJSON, and CSV inputs ' \
                     'record by record without loading the full source into memory.'
  spec.homepage = 'https://github.com/ydah/fibrio'
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 3.1'

  spec.metadata['rubygems_mfa_required'] = 'true'

  spec.files = Dir['lib/**/*.rb', 'README.md', 'CHANGELOG.md', 'LICENSE.txt']
  spec.require_paths = ['lib']

  spec.add_development_dependency 'rake', '~> 13.0'
  spec.add_development_dependency 'rspec', '~> 3.13'
end
