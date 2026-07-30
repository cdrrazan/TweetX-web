# frozen_string_literal: true

# Everything here runs before any application file is loaded, which matters for
# three reasons:
#
#   1. Sinatra reads RACK_ENV at load time to decide whether to boot a server.
#   2. app.rb builds its session middleware from SESSION_SECRET at load time.
#   3. scheduler.rb calls dotenv/load, which does NOT override variables that
#      are already set — so assigning here keeps a developer's real .env from
#      leaking live X API credentials into the suite.
ENV['RACK_ENV'] = 'test'
ENV['APP_ENV'] = 'test'
# Rack::Session::Cookie rejects a secret shorter than 64 characters, so this
# placeholder is padded to that length rather than being a readable phrase.
ENV['SESSION_SECRET'] ||= ('session-secret-used-only-by-the-test-suite' * 2)[0, 64]
ENV['TWEETX_USER'] ||= 'test-user'
ENV['TWEETX_PASS'] ||= 'test-pass'
ENV['X_USERNAME'] ||= 'test-handle'

# Scheduler refuses to post when any of these is blank, so the suite needs
# placeholders to exercise the posting path at all. They are never sent
# anywhere: X::Client is stubbed globally below.
ENV['X_API_KEY'] ||= 'test-api-key'
ENV['X_API_KEY_SECRET'] ||= 'test-api-key-secret'
ENV['X_ACCESS_TOKEN'] ||= 'test-access-token'
ENV['X_ACCESS_TOKEN_SECRET'] ||= 'test-access-token-secret'

require 'csv'
require 'fileutils'
require 'tmpdir'

Dir[File.expand_path('support/**/*.rb', __dir__)].each { |file| require file }

RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  config.shared_context_metadata_behavior = :apply_to_host_groups
  config.disable_monkey_patching!
  config.order = :random
  Kernel.srand config.seed

  config.include CsvFixtures

  # No spec may ever construct a real X::Client. Even with credentials present
  # in the environment, every Scheduler built during the suite talks to a fake.
  config.before do
    allow(X::Client).to receive(:new).and_return(FakeXClient.new) if defined?(X::Client)
  end
end
