<div align="center">

# Fibrio

<p align="center">
  <a href="https://rubygems.org/gems/fibrio"><img src="https://img.shields.io/gem/v/fibrio?style=flat-square&amp;label=gem&amp;color=319e8c&amp;logo=rubygems&amp;logoColor=white" alt="RubyGems version"></a>
  <a href="https://rubygems.org/gems/fibrio"><img src="https://img.shields.io/gem/dt/fibrio?style=flat-square&amp;label=downloads&amp;color=4d69af" alt="Total RubyGems downloads"></a>
  <a href="fibrio.gemspec"><img src="https://img.shields.io/badge/Ruby-3.1%2B-cc342d?style=flat-square&amp;logo=ruby&amp;logoColor=white" alt="Ruby &gt;= 3.1"></a>
  <a href="https://github.com/ydah/fibrio/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/ydah/fibrio/ci.yml?style=flat-square&amp;branch=main&amp;label=CI" alt="CI status"></a>
  <a href="LICENSE.txt"><img src="https://img.shields.io/badge/license-MIT-356aa0?style=flat-square" alt="MIT license"></a>
</p>

<p align="center">
  <a href="https://github.com/ydah/fibrio/actions/workflows/codeql.yml"><img src="https://img.shields.io/github/actions/workflow/status/ydah/fibrio/codeql.yml?style=flat-square&amp;branch=main&amp;label=CodeQL" alt="CodeQL status"></a>
  <a href="https://github.com/ydah/fibrio/actions/workflows/zizmor.yml"><img src="https://img.shields.io/github/actions/workflow/status/ydah/fibrio/zizmor.yml?style=flat-square&amp;branch=main&amp;label=zizmor" alt="zizmor status"></a>
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/changelog-history-626b80?style=flat-square" alt="Changelog"></a>
  <a href="https://github.com/ydah/fibrio/issues"><img src="https://img.shields.io/github/issues/ydah/fibrio?style=flat-square&amp;label=issues" alt="Open issues"></a>
</p>

<p align="center">
  <a href="#installation">Installation</a> · <a href="#usage">Usage</a>
</p>

</div>

`fibrio` is a small Ruby gem for reading large JSON array, NDJSON, and CSV inputs one record at a time. It keeps Fiber usage inside `Fibrio::Stream`, so callers can use the normal `Enumerable` API.

## Installation

```ruby
gem "fibrio"
```

Then require it:

```ruby
require "fibrio"
```

## Usage

```ruby
Fibrio.open("data.json", format: :json) do |stream|
  stream.each do |record|
    process(record)
  end
end
```

`each` returns an `Enumerator` when no block is given, so lazy chains work as expected:

```ruby
stream = Fibrio.open("data.json", format: :json)
top10 = stream.each.lazy.select { |record| record["active"] }.first(10)
stream.close
```

CSV with no header row returns arrays:

```ruby
Fibrio.open("data.csv", format: :csv, headers: false) do |stream|
  stream.each { |row| p row }
end
```

String input is accepted as data when it is not an existing file path:

```ruby
Fibrio.open("[1,2,3]", format: :json) do |stream|
  stream.each { |number| p number }
end
```

Top-level JSON objects can stream an array nested at a known path:

```ruby
Fibrio.open('{"payload":{"records":[{"id":1},{"id":2}]}}', format: :json, path: %w[payload records]) do |stream|
  stream.each { |record| p record["id"] }
end
```

NDJSON uses one JSON value per non-empty line:

```ruby
Fibrio.open(%({"id":1}\n{"id":2}\n), format: :ndjson) do |stream|
  stream.each { |record| p record["id"] }
end
```

## Supported Formats

- JSON: top-level arrays, or object-contained arrays selected with `path:`.
- NDJSON: blank lines are skipped. Each non-empty line is parsed with Ruby's standard `json` library.
- CSV: `headers: true` by default yields hashes. `headers: false` yields arrays. Quoted newlines are supported.

## Memory Benchmark

From a source checkout, run the benchmark with:

```sh
ruby benchmark/memory.rb 250000
```

The benchmark generates temporary files, reads them in a child process, and polls peak RSS from the parent process.
Fibrio rows iterate through records without retaining them; eager rows keep the parsed collection in memory.
Peak RSS includes the Ruby VM baseline, so absolute numbers vary by Ruby version and platform.

Example result on Ruby 4.0.0 arm64-darwin24 with 250,000 records:

| Format | Reader | Input MiB | Records | Seconds | Peak RSS MiB |
| --- | --- | ---: | ---: | ---: | ---: |
| JSON | Fibrio | 20.07 | 250,000 | 14.710 | 39.4 |
| JSON | JSON.parse(File.read) | 20.07 | 250,000 | 0.069 | 105.4 |
| NDJSON | Fibrio | 20.07 | 250,000 | 0.220 | 25.6 |
| NDJSON | File.readlines + JSON.parse | 20.07 | 250,000 | 0.182 | 127.6 |
| CSV | Fibrio | 9.10 | 250,000 | 2.640 | 33.3 |
| CSV | CSV.read(headers: true) | 9.10 | 250,000 | 0.826 | 192.8 |

The tradeoff is intentional: Fibrio prioritizes bounded memory use for large inputs over loading everything as fast as possible.

## Known Limitations

- Each individual record must fit in memory.
