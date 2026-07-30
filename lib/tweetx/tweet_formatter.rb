# frozen_string_literal: true

module Tweetx
  # Presentation rules applied to a tweet before it is posted or previewed.
  # Shared by the Sinatra dashboard and the CLI scheduler so the preview shown
  # in the UI always matches what actually gets sent to X.
  #
  # Registered with +helpers+ in app.rb so views can call format_tweet bare,
  # and included into Scheduler so the CLI gets the same behaviour.
  module TweetFormatter
    # extend self keeps these usable both as TweetFormatter.format_tweet and as
    # public instance methods on anything that includes the module. module_function
    # would make the included copies private and break the scheduler.format_tweet
    # call in app.rb, so RuboCop's suggestion is wrong for this module.
    # rubocop:disable Style/ModuleFunction
    extend self
    # rubocop:enable Style/ModuleFunction

    # Formats raw tweet text for posting.
    #
    # Two rules, each applied to the first match only:
    #   1. break the paragraph after the first sentence
    #   2. push the first hashtag onto its own line
    #
    # @param text [String] raw tweet body as stored in the CSV
    # @return [String] formatted tweet text
    def format_tweet(text)
      # Add a line break after the first sentence.
      formatted = text.sub('. ', ".\n\n")

      # Move the first hashtag onto its own line.
      formatted.sub(/(#\w+)/, "\n\n\\1")
    end
  end
end
