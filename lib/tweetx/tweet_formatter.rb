# frozen_string_literal: true

module Tweetx
  # Presentation rules applied to a tweet before it is posted or previewed.
  # Shared by the Sinatra dashboard and the CLI scheduler so the preview shown
  # in the UI always matches what actually gets sent to X.
  module TweetFormatter
    extend self

    # Format tweet text for display (add breaks and move hashtags)
    # @param text [String] raw tweet text
    # @return [String] formatted tweet text
    def format_tweet(text)
      formatted = text.sub(/\. /, ".\n\n")
      formatted.sub(/(#[\w]+)/, "\n\n\\1")
    end
  end
end
