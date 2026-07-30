# frozen_string_literal: true

# TweetX Gemfile
# Ruby dependency management file for TweetX application
# Defines all gem dependencies required for the project

source 'https://rubygems.org'

# Ruby version specification
ruby '3.2.2'

# CLI Framework
gem 'thor' # CLI framework for command-line interface

# Configuration & Environment Management
gem 'dotenv' # Load environment variables from .env file

# Twitter/X API Integration
gem 'x' # Official Twitter/X API gem for posting tweets

# Standard Library & Utilities
gem 'csv' # CSV file parsing and manipulation
gem 'debug' # Debugging tools for development
gem 'time' # Time manipulation utilities
gem 'tzinfo' # Timezone information and conversions

# Web Framework & Server
gem 'byebug' # Interactive debugging for Ruby
gem 'rackup' # Rack server for running the web app
gem 'sinatra' # Lightweight web framework
gem 'sinatra-contrib' # Additional Sinatra extensions
gem 'sinatra-flash' # Flash message support for Sinatra
gem 'webrick' # HTTP server library

# Tests & Linting
# Not needed to serve the dashboard, so deployments can skip this group with
# BUNDLE_WITHOUT=development:test.
group :development, :test do
  gem 'rack-test' # request specs for the Sinatra routes
  gem 'rspec' # test framework
  gem 'rubocop', require: false # style and lint checks
  gem 'rubocop-rspec', require: false # RSpec-specific cops
end
