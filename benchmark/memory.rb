# frozen_string_literal: true

require 'csv'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

require_relative '../lib/fibrio'

BenchmarkCase = Struct.new(:format, :reader, :id, :path, :input_mib, keyword_init: true)
BenchmarkResult = Struct.new(:format, :reader, :input_mib, :records, :seconds, :peak_rss_mib, keyword_init: true)

DEFAULT_RECORDS = 100_000
POLL_INTERVAL_SECONDS = Float(ENV.fetch('FIBRIO_BENCH_POLL_INTERVAL', '0.01'))
HOLD_SECONDS = Float(ENV.fetch('FIBRIO_BENCH_HOLD_SECONDS', '0.15'))

def main
  run_worker(ARGV[1], ARGV[2]) if ARGV[0] == '--worker'

  records = Integer(ARGV.fetch(0, ENV.fetch('FIBRIO_BENCH_RECORDS', DEFAULT_RECORDS.to_s)))

  Dir.mktmpdir('fibrio-benchmark') do |dir|
    paths = generate_inputs(dir, records)
    results = benchmark_cases(paths).map { |benchmark_case| measure(benchmark_case) }

    print_report(records, paths, results)
  end
end

def generate_inputs(dir, records)
  paths = {
    json: File.join(dir, 'records.json'),
    ndjson: File.join(dir, 'records.ndjson'),
    csv: File.join(dir, 'records.csv')
  }

  write_json_array(paths.fetch(:json), records)
  write_ndjson(paths.fetch(:ndjson), records)
  write_csv(paths.fetch(:csv), records)

  paths
end

def write_json_array(path, records)
  File.open(path, 'wb') do |file|
    file << '['
    records.times do |index|
      file << ',' if index.positive?
      file << record_for(index).to_json
    end
    file << ']'
  end
end

def write_ndjson(path, records)
  File.open(path, 'wb') do |file|
    records.times do |index|
      file << record_for(index).to_json << "\n"
    end
  end
end

def write_csv(path, records)
  File.open(path, 'wb') do |file|
    file << "id,name,active,score,category\n"
    records.times do |index|
      file << "#{index},record-#{index},#{index.even?},#{index % 1000},#{category_for(index)}\n"
    end
  end
end

def record_for(index)
  {
    id: index,
    name: "record-#{index}",
    active: index.even?,
    score: index % 1000,
    category: category_for(index)
  }
end

def category_for(index)
  "group-#{index % 32}"
end

def benchmark_cases(paths)
  [
    BenchmarkCase.new(format: 'JSON', reader: 'Fibrio', id: 'fibrio-json',
                      path: paths.fetch(:json), input_mib: mib_for(paths.fetch(:json))),
    BenchmarkCase.new(format: 'JSON', reader: 'JSON.parse(File.read)', id: 'stdlib-json',
                      path: paths.fetch(:json), input_mib: mib_for(paths.fetch(:json))),
    BenchmarkCase.new(format: 'NDJSON', reader: 'Fibrio', id: 'fibrio-ndjson',
                      path: paths.fetch(:ndjson), input_mib: mib_for(paths.fetch(:ndjson))),
    BenchmarkCase.new(format: 'NDJSON', reader: 'File.readlines + JSON.parse', id: 'stdlib-ndjson',
                      path: paths.fetch(:ndjson), input_mib: mib_for(paths.fetch(:ndjson))),
    BenchmarkCase.new(format: 'CSV', reader: 'Fibrio', id: 'fibrio-csv',
                      path: paths.fetch(:csv), input_mib: mib_for(paths.fetch(:csv))),
    BenchmarkCase.new(format: 'CSV', reader: 'CSV.read(headers: true)', id: 'stdlib-csv',
                      path: paths.fetch(:csv), input_mib: mib_for(paths.fetch(:csv)))
  ]
end

def measure(benchmark_case)
  output = +''
  error = +''
  peak_rss_kb = 0

  Open3.popen3(RbConfig.ruby, __FILE__, '--worker', benchmark_case.id, benchmark_case.path) do |stdin, stdout, stderr, wait_thread|
    stdin.close
    pid = wait_thread.pid

    until wait_thread.join(POLL_INTERVAL_SECONDS)
      peak_rss_kb = [peak_rss_kb, rss_kb(pid)].max
    end

    peak_rss_kb = [peak_rss_kb, rss_kb(pid)].max
    output = stdout.read
    error = stderr.read

    raise "#{benchmark_case.reader} failed:\n#{error}" unless wait_thread.value.success?
  end

  records, seconds = output.strip.split("\t")

  BenchmarkResult.new(
    format: benchmark_case.format,
    reader: benchmark_case.reader,
    input_mib: benchmark_case.input_mib,
    records: Integer(records),
    seconds: Float(seconds),
    peak_rss_mib: peak_rss_kb / 1024.0
  )
end

def rss_kb(pid)
  output = IO.popen(['ps', '-o', 'rss=', '-p', pid.to_s], &:read)
  Integer(output.strip, exception: false) || 0
rescue Errno::ENOENT
  raise 'ps is required to measure peak RSS'
end

def run_worker(id, path)
  started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  records = worker_record_count(id, path)
  seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at

  puts "#{records}\t#{format('%.6f', seconds)}"
  $stdout.flush
  sleep HOLD_SECONDS
  exit
end

def worker_record_count(id, path)
  case id
  when 'fibrio-json'
    count_fibrio(path, :json)
  when 'stdlib-json'
    retain(::JSON.parse(File.read(path))).length
  when 'fibrio-ndjson'
    count_fibrio(path, :ndjson)
  when 'stdlib-ndjson'
    retain(File.readlines(path, chomp: true).reject(&:empty?).map { |line| ::JSON.parse(line) }).length
  when 'fibrio-csv'
    count_fibrio(path, :csv)
  when 'stdlib-csv'
    retain(::CSV.read(path, headers: true)).length
  else
    raise ArgumentError, "unknown benchmark case: #{id.inspect}"
  end
end

def count_fibrio(path, format)
  count = 0
  Fibrio.open(path, format: format) do |stream|
    stream.each { count += 1 }
  end
  count
end

def retain(value)
  $retained_value = value
end

def print_report(records, paths, results)
  puts "# Fibrio memory benchmark"
  puts
  puts "- Ruby: #{RUBY_DESCRIPTION}"
  puts "- Records: #{format_integer(records)}"
  puts "- Peak RSS includes the Ruby VM baseline."
  puts "- Inputs: JSON #{format('%.2f', mib_for(paths.fetch(:json)))} MiB, " \
       "NDJSON #{format('%.2f', mib_for(paths.fetch(:ndjson)))} MiB, " \
       "CSV #{format('%.2f', mib_for(paths.fetch(:csv)))} MiB"
  puts
  puts '| Format | Reader | Input MiB | Records | Seconds | Peak RSS MiB |'
  puts '| --- | --- | ---: | ---: | ---: | ---: |'
  results.each do |result|
    puts "| #{result.format} | #{result.reader} | #{format('%.2f', result.input_mib)} | " \
         "#{format_integer(result.records)} | #{format('%.3f', result.seconds)} | " \
         "#{format('%.1f', result.peak_rss_mib)} |"
  end
end

def mib_for(path)
  File.size(path) / 1024.0 / 1024.0
end

def format_integer(value)
  value.to_s.reverse.gsub(/(\d{3})(?=\d)/, '\\1,').reverse
end

main
