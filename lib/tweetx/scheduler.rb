# frozen_string_literal: true

# TweetX Scheduler Module
# Handles tweet scheduling, posting, and management logic
# Interacts with Twitter/X API and CSV data files

require 'csv'
require 'dotenv/load'
require 'securerandom'
require 'time'
require 'x'
require 'debug'
require 'tzinfo'
require_relative 'tweet_formatter'

# Picks, posts and records scheduled tweets.
#
# The only X API client in the project. Used by the CLI for every command, and
# by the web app only in POST /tweet-now/:id. Data paths are absolute, built
# from ROOT_DIR, unlike app.rb's relative ones.
#
# @example Preview the tweet for the current hour
#   Scheduler.new.preview
class Scheduler
  include Tweetx::TweetFormatter

  # Directory paths for data files
  ROOT_DIR = File.expand_path('../../', __dir__)
  DATA_DIR = File.join(ROOT_DIR, 'data')

  # CSV file paths
  TWEET_COLLECTION_FILE = File.join(DATA_DIR, 'tweet_collection.csv')
  TWEET_PUBLISHED_FILE = File.join(DATA_DIR, 'tweet_published.csv')

  # Initialize Scheduler with Twitter API client
  # Sets up X API client using environment variables. Blank credentials are not
  # an error here; post_tweet checks for them before calling out.
  # @return [Scheduler]
  def initialize
    @client = X::Client.new(
      api_key: ENV.fetch('X_API_KEY', nil),
      api_key_secret: ENV.fetch('X_API_KEY_SECRET', nil),
      access_token: ENV.fetch('X_ACCESS_TOKEN', nil),
      access_token_secret: ENV.fetch('X_ACCESS_TOKEN_SECRET', nil)
    )
  end

  # Execute tweet posting workflow
  # Selects appropriate tweet, validates, and posts to Twitter
  #
  # The return value is what the CLI turns into an exit status, so it
  # distinguishes "nothing to do" from "tried and failed". Having nothing to
  # post is normal — it happens every night between 00:00 and 05:00 — and must
  # not fail the scheduled job. A rejected API call must.
  #
  # @param dry_run [Boolean] if true, only preview without posting
  # @return [Boolean] false only if posting was attempted and failed
  def run(dry_run: false)
    selected = select_tweet

    if selected.nil?
      puts '🚫 No text available to tweet.'
      return true
    end

    category, tweet = selected

    formatted_tweet = format_tweet(tweet)
    unless valid_tweet?(formatted_tweet)
      puts "⚠️ Skipping invalid tweet (empty or >280 characters): #{formatted_tweet.inspect}"
      return true
    end

    if dry_run
      puts "🤖 [DRY RUN] Would tweet:\n#{formatted_tweet}"
      return true
    end

    post_tweet(formatted_tweet, category, tweet)
  end

  # Posts to X and records the result.
  #
  # @param formatted_tweet [String] the text actually sent
  # @param category [String] category of the selected tweet
  # @param tweet [String] the raw body, as stored in the CSV
  # @return [Boolean] true if the API accepted the tweet
  def post_tweet(formatted_tweet, category, tweet)
    # Check before calling out, because X answers a request signed with empty
    # credentials and one signed with rejected credentials identically: 401
    # "Unauthorized". Without this you cannot tell a secret that never arrived
    # from a token that has been revoked.
    missing = missing_credentials
    unless missing.empty?
      puts "❌ Not posting: no value for #{missing.join(', ')}."
      puts '   In GitHub Actions these come from repository secrets; locally from .env.'
      return false
    end

    response = @client.post('tweets', { text: formatted_tweet }.to_json)
    obj_id = response.dig(:data, :id) || response.dig('data', 'id')

    unless obj_id
      # A 2xx with no id should not be possible, but silently treating it as
      # success would drop the tweet without recording it.
      puts '❌ Failed to tweet: the API accepted the request but returned no tweet id.'
      puts "   Response: #{response.inspect}"
      return false
    end

    puts "✅ Tweeted: #{tweet}"
    send_to_published(obj_id, category, tweet)
    true
  rescue X::HTTPError => e
    puts "❌ Failed to tweet: HTTP #{e.code} — #{e.message}"
    puts "   Response body: #{e.response.body}" if e.response.respond_to?(:body)
    puts credential_hint(e.code)
    false
  rescue StandardError => e
    puts "❌ Failed to tweet: #{e.class} — #{e.message}"
    false
  end

  # The four OAuth 1.0a values without which no post can succeed.
  REQUIRED_CREDENTIALS = %w[
    X_API_KEY
    X_API_KEY_SECRET
    X_ACCESS_TOKEN
    X_ACCESS_TOKEN_SECRET
  ].freeze

  # @return [Array<String>] names of credentials that are unset or blank
  def missing_credentials
    REQUIRED_CREDENTIALS.select { |name| ENV.fetch(name, nil).to_s.strip.empty? }
  end

  # Turns the two auth failures that actually happen into something actionable.
  # They are easy to confuse and the fixes are completely different.
  #
  # @param code [String, Integer] HTTP status returned by X
  # @return [String] guidance to print, or an empty string
  def credential_hint(code)
    case code.to_s
    when '401'
      '   401 means X rejected the credentials themselves. The four OAuth 1.0a ' \
      "values must come from one app and be current:\n   " \
      'X_API_KEY / X_API_KEY_SECRET (app) and X_ACCESS_TOKEN / ' \
      "X_ACCESS_TOKEN_SECRET (user).\n   " \
      'Regenerating any of them, or changing the app permissions, ' \
      'invalidates the old access token — regenerate the token pair after ' \
      'any permission change.'
    when '403'
      '   403 means the credentials are valid but not allowed to post. Check ' \
      'that the app has Read and Write permissions, that the access token ' \
      'was regenerated after that was set, and that the app belongs to a Project.'
    else
      ''
    end
  end

  # Validate tweet text
  # @param text [String] tweet text to validate
  # @return [Boolean] true if tweet is valid (not empty, ≤ 280 chars)
  def valid_tweet?(text)
    return false if text.nil? || text.strip.empty? || text.length > 280

    true
  end

  # Select a tweet to post based on current hour and category
  # @return [Array, nil] array containing [category, tweet] or nil if none available
  def select_tweet
    return nil unless File.exist?(TWEET_COLLECTION_FILE)

    all_tweets = CSV.read(TWEET_COLLECTION_FILE, headers: true)
    published = published_tweets
    category = category_for_current_hour
    # Report the hour the category was actually derived from. This used to print
    # Time.now.hour, which on a UTC CI runner showed 15 next to a category
    # chosen for 21:00 Kathmandu — the two never matched and it read as a bug.
    puts "🕒 Current time: #{my_timezone.strftime('%H:%M %Z')} → Category: #{category || 'unspecified'}"

    # Only select tweets in the current category
    tweets_by_category = category ? all_tweets.select { |row| row['category'] == category } : []

    # Only use unpublished tweets in that category
    unpublished_tweets = tweets_by_category.reject { |row| published.include?(row['tweet']) }

    if unpublished_tweets.empty?
      puts "⚠️ No unpublished tweets available in category '#{category}'. Skipping tweet."
      return nil
    end

    unpublished = unpublished_tweets.sample
    [unpublished['category'], unpublished['tweet']]
  end

  # Get list of all published tweet texts
  # @return [Array] array of published tweet text strings
  def published_tweets
    return [] unless File.exist?(TWEET_PUBLISHED_FILE)

    CSV.read(TWEET_PUBLISHED_FILE, headers: true).map { |row| row['tweet'] }
  end

  # Save a tweeted item to published tweets CSV
  # @param id [String] tweet ID from Twitter API
  # @param category [String] tweet category
  # @param text [String] tweet content
  # @return [void]
  def send_to_published(id, category, text)
    CSV.open(TWEET_PUBLISHED_FILE, 'a+') do |csv|
      # `csv` is a CSV handle opened for append, not an Array. RuboCop suggests
      # none?, but counting the rows already in the file is what decides whether
      # a header is still needed, so the intent is clearer spelled out.
      csv << %w[id category tweet timestamp] if csv.count.zero? # rubocop:disable Style/CollectionQuerying
      timestamp = Time.now.utc.iso8601

      csv << [id, category, text, timestamp]
    end
  end

  # Preview the tweet that would be posted next
  # @return [void]
  def preview
    tweet_info = select_tweet

    if tweet_info.nil?
      puts '🚫 No tweet available to preview.'
    else
      puts "🔍 Previewing tweet for category: #{tweet_info[0]}"
      puts '-' * 60
      puts format_tweet(tweet_info[1])
      puts '-' * 60
      puts "🕒 Time slot: #{my_timezone.strftime('%I:%M %p %Z')}"
    end
  end

  # Determine category for current hour based on time-based categories
  # Categories: 5-8: Motivation, 9-12: Devtip, 13-16: Branding, 17-20: Builtwith, 21-23: Ebook
  # @return [String, nil] category name for current hour or nil
  def category_for_current_hour
    hour = my_timezone.hour

    case hour
    when 5..8 then 'Motivation'
    when 9..12 then 'Devtip'
    when 13..16 then 'Branding'
    when 17..20 then 'Builtwith'
    when 21..23 then 'Ebook'
    end
  end

  # List all unpublished tweets
  # @return [void]
  def list_tweets
    all = CSV.read(TWEET_COLLECTION_FILE, headers: true)
    published = published_tweets
    unpublished = all.reject { |row| published.include?(row['tweet']) }

    if unpublished.empty?
      puts '📭 No unpublished tweets found.'
    else
      puts '📋 Unpublished tweets:'
      unpublished.each_with_index do |row, i|
        puts "#{i + 1}. [#{row['category']}] #{row['tweet']}"
      end
    end
  end

  # List all published tweets
  # @return [void]
  def list_published
    if File.exist?(TWEET_PUBLISHED_FILE)
      published = CSV.read(TWEET_PUBLISHED_FILE, headers: true)
      puts '🗃 Published tweets:'
      published.each_with_index do |row, i|
        puts "#{i + 1}. #{row['tweet']}"
      end
    else
      puts '📭 No published tweets yet.'
    end
  end

  # Add a new tweet to the collection
  # @param text [String] tweet content
  # @param category [String] tweet category
  # @return [void]
  def add_tweet(text, category)
    CSV.open(TWEET_COLLECTION_FILE, 'a+') do |csv|
      # See the note in send_to_published: `csv` is an append handle, and the
      # row count is what decides whether a header still has to be written.
      csv << %w[id category tweet] if csv.count.zero? # rubocop:disable Style/CollectionQuerying
      id = SecureRandom.uuid
      csv << [id, category, text]
    end
    puts "✅ Added tweet to queue under '#{category}'"
  end

  # Find an upcoming tweet by its ID
  # @param id [String] tweet ID to search for
  # @return [Hash, nil] tweet hash or nil if not found
  def find_upcoming_by_id(id)
    all = CSV.read(TWEET_COLLECTION_FILE, headers: true)
    row = all.find { |r| r['id'] == id }
    return nil unless row

    { id: row['id'], category: row['category'], tweet: row['tweet'] }
  end

  # Remove a tweet from the collection (after publishing)
  # @param id [String] tweet ID to remove
  # @return [void]
  def remove_from_tweet_collection(id)
    all = CSV.read(TWEET_COLLECTION_FILE, headers: true)
    updated = all.reject { |r| r['id'] == id }
    CSV.open(TWEET_COLLECTION_FILE, 'w') do |csv|
      csv << all.headers
      updated.each { |r| csv << r }
    end
  end

  # Post a tweet and return its ID and URL
  # @param text [String] tweet content to post
  # @return [Hash] hash containing :id and :url
  def post_tweet_and_get_id_url(text)
    tweet_obj = @client.post('tweets', { text: text }.to_json)
    id = tweet_obj.dig('data', 'id')
    url = "https://x.com/#{ENV.fetch('X_USERNAME', nil)}/status/#{id}"
    { id: id, url: url }
  end

  # Get current time in specified timezone
  # @param city [String] timezone name (default: 'Asia/Kathmandu')
  # @return [Time] current time in specified timezone
  def my_timezone(city = 'Asia/Kathmandu')
    tz = TZInfo::Timezone.get(city)
    tz.now
  end
end
