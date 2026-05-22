# Fibrio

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

## Known Limitations

- Each individual record must fit in memory.
