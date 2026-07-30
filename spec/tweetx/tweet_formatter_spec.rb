# frozen_string_literal: true

require_relative '../../lib/tweetx/tweet_formatter'

RSpec.describe Tweetx::TweetFormatter do
  # The module is used two ways — as a Sinatra helper (bare call in a view) and
  # included into Scheduler — so both entry points are exercised.
  let(:includer) { Class.new { include Tweetx::TweetFormatter }.new }

  describe '#format_tweet' do
    it 'breaks the paragraph after the first sentence' do
      expect(described_class.format_tweet('One. Two. Three.')).to start_with("One.\n\nTwo.")
    end

    it 'only breaks after the first sentence, leaving later ones inline' do
      expect(described_class.format_tweet('One. Two. Three.')).to eq("One.\n\nTwo. Three.")
    end

    it 'moves the first hashtag onto its own line' do
      expect(described_class.format_tweet('Ship it #ruby')).to eq("Ship it \n\n#ruby")
    end

    it 'leaves trailing hashtags after the first one in place' do
      formatted = described_class.format_tweet('Ship it #ruby #sinatra')

      expect(formatted).to eq("Ship it \n\n#ruby #sinatra")
    end

    it 'applies both rules when a tweet has a sentence break and a hashtag' do
      formatted = described_class.format_tweet('Built a thing. It posts tweets #ruby')

      expect(formatted).to eq("Built a thing.\n\nIt posts tweets \n\n#ruby")
    end

    it 'returns text without a period or hashtag unchanged' do
      expect(described_class.format_tweet('no punctuation here')).to eq('no punctuation here')
    end

    it 'does not break on a period that is not followed by a space' do
      expect(described_class.format_tweet('rspec-3.13 is out')).to eq('rspec-3.13 is out')
    end

    it 'returns an empty string unchanged' do
      expect(described_class.format_tweet('')).to eq('')
    end

    it 'is available as a public instance method on including classes' do
      # Guards the extend self choice: module_function would make this private
      # and break the scheduler.format_tweet call in app.rb.
      expect(includer.format_tweet('One. Two.')).to eq("One.\n\nTwo.")
    end
  end
end
