# script/map_exchanges_to_cryptos.rb
# Usage: rails runner script/map_exchanges_to_cryptos.rb
require 'net/http'
require 'uri'
require 'json'
require 'fileutils'

CACHE_DIR = Rails.root.join('tmp', 'exchange_cache')
FileUtils.mkdir_p(CACHE_DIR)

# Small mapping fixes for Kraken etc.
NORMALIZE_MAP = {
  'XBT' => 'BTC',
  'XBT' => 'BTC',
  'XDG' => 'DOGE',
  'IOT' => 'IOTA',
  'BCH' => 'BCH', # passthrough example
  # add more exceptions if needed
}.freeze

# Utilities
def fetch_json_with_cache(url, cache_key:, ttl: 3600)
  cache_file = CACHE_DIR.join("#{cache_key}.json")
  if File.exist?(cache_file) && (Time.now - File.mtime(cache_file) < ttl)
    puts "Using cached #{cache_key}"
    return JSON.parse(File.read(cache_file))
  end

  uri = URI(url)
  puts "Fetching #{url}"
  resp = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https', read_timeout: 15) do |http|
    http.get(uri.request_uri)
  end

  unless resp.is_a?(Net::HTTPSuccess)
    puts "HTTP error fetching #{url}: #{resp.code}"
    return nil
  end

  json = JSON.parse(resp.body)
  File.write(cache_file, JSON.generate(json))
  json
rescue => e
  puts "Error fetching #{url}: #{e.class} #{e.message}"
  nil
end

def normalize_symbol(sym)
  return nil if sym.nil?
  s = sym.to_s.upcase.strip
  s = s.gsub(/[^A-Z0-9]/, '') # remove non-alphanum to unify (eg. remove '-' '/')
  # apply known replacements
  NORMALIZE_MAP.fetch(s, s)
end

# --- 1) Binance ---
def fetch_binance_assets
  json = fetch_json_with_cache('https://api.binance.com/api/v3/exchangeInfo', cache_key: 'binance_exchange_info', ttl: 24*3600)
  return [] unless json && json['symbols']
  assets = json['symbols'].map { |s| normalize_symbol(s['baseAsset']) }.uniq.compact
  { exchange: 'Binance', assets: assets }
end

# --- 2) Kraken ---
def fetch_kraken_assets
  assets_json = fetch_json_with_cache('https://api.kraken.com/0/public/Assets', cache_key: 'kraken_assets', ttl: 24*3600)
  pairs_json  = fetch_json_with_cache('https://api.kraken.com/0/public/AssetPairs', cache_key: 'kraken_pairs', ttl: 24*3600)
  return { exchange: 'Kraken', assets: [] } if assets_json.nil? || pairs_json.nil?

  # Kraken: assets_json['result'] maps asset code -> info, e.g. 'XXBT' -> { 'altname' => 'XBT' }
  asset_map = {}
  assets_json['result'].each do |code, info|
    # prefer altname if present, else code
    asset_map[code] = (info['altname'] || code).upcase
  end

  # asset pairs contain 'base' field with asset code
  assets = pairs_json['result'].map do |pair_key, pair_info|
    base_code = pair_info['base'] # e.g. 'XXBT'
    mapped = asset_map[base_code] || base_code
    normalize_symbol(mapped)
  end.compact.uniq

  { exchange: 'Kraken', assets: assets }
end

# --- 3) Bitget ---
def fetch_bitget_assets
  # public products endpoint - may differ depending on Bitget API version; try the common endpoint:
  json = fetch_json_with_cache('https://www.bitget.site/api/v2/spot/public/products', cache_key: 'bitget_products', ttl: 24*3600)
  # Alternative endpoints may be needed if API structure differs.
  assets = []
  if json.is_a?(Array)
    assets = json.map { |p| normalize_symbol(p['baseCoin'] || p['base'] || p['baseAsset']) }.compact.uniq
  elsif json.is_a?(Hash) && json['data'].is_a?(Array)
    assets = json['data'].map { |p| normalize_symbol(p['baseCoin'] || p['base'] || p['baseAsset']) }.compact.uniq
  end
  { exchange: 'Bitget', assets: assets }
end

# --- Matching logic ---
def find_crypto_by_symbol(sym)
  return nil if sym.nil? || sym.empty?
  Cryptocurrency.where('upper(symbol) = ?', sym.upcase).first
end

def find_crypto_by_cg_id(sym)
  return nil if sym.nil? || sym.empty?
  Cryptocurrency.where('lower(cg_id) = ?', sym.downcase).first
end

def find_crypto_by_name_fragment(sym)
  return nil if sym.nil? || sym.empty?
  s = sym.downcase
  Cryptocurrency.find_by('lower(name) LIKE ?', "%#{s}%")
end

def attach_exchange_to_crypto(crypto, exchange_name, market_pair = nil)
  ex = Exchange.find_or_create_by!(name: exchange_name) do |e|
    e.slug = exchange_name.parameterize
    e.source = 'exchange_scan'
  end

  ce = CryptocurrenciesExchange.find_or_initialize_by(cryptocurrency_id: crypto.id, exchange_id: ex.id)
  ce.market_pair ||= market_pair
  if ce.new_record? || ce.changed?
    ce.save!
    puts "Attached #{crypto.cg_id} -> #{exchange_name} (pair=#{market_pair})"
  else
    # exists already
  end
end

# Run the scan
puts "Starting exchange scan and mapping..."

sources = []
sources << fetch_binance_assets
sources << fetch_kraken_assets
sources << fetch_bitget_assets

unmatched = Hash.new { |h,k| h[k] = [] }
matched_count = 0

sources.each do |src|
  next unless src && src[:assets]
  exchange = src[:exchange]
  src[:assets].each do |asset_sym|
    next if asset_sym.nil? || asset_sym.empty?

    # 1) direct symbol match
    crypto = find_crypto_by_symbol(asset_sym)

    # 2) cg_id match (some cg_id are lowercase 'bitcoin' etc.)
    crypto ||= find_crypto_by_cg_id(asset_sym)

    # 3) fuzzy by name fragment
    crypto ||= find_crypto_by_name_fragment(asset_sym)

    if crypto
      attach_exchange_to_crypto(crypto, exchange)
      matched_count += 1
    else
      unmatched[exchange] << asset_sym
    end
  end
end

puts "Scan complete. Matched associations: #{matched_count}"
puts "Unmatched samples (first 20 per exchange):"
unmatched.each do |ex, arr|
  puts "#{ex}: #{arr.uniq.first(20).join(', ')}"
end

puts "Done. Review unmatched assets and consider manual mapping or improving NORMALIZE_MAP."
