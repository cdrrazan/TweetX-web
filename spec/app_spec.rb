# frozen_string_literal: true

require 'json'
require 'rack/test'
require_relative '../app'

RSpec.describe 'TweetX dashboard' do
  include Rack::Test::Methods

  def app
    Sinatra::Application
  end

  # Both sets of constants are redirected. app.rb reads the relative ones, but
  # POST /tweet-now/:id builds a Scheduler, which reads its own absolute ones —
  # without the second call that route would mutate the real data/ files.
  before do
    point_web_app_at_fixtures
    point_scheduler_at_fixtures
    write_categories(%w[Devtip Ebook])
    write_collection([%w[aaa1 Devtip Queued], ['bbb2', 'Ebook', 'Also queued']])
    write_published([['zzz9', 'Devtip', 'Old news', '2026-07-30T00:00:00Z']])
  end

  def log_in
    post '/login', username: ENV.fetch('TWEETX_USER'), password: ENV.fetch('TWEETX_PASS')
  end

  describe 'authentication' do
    it 'redirects an anonymous visitor to the login page' do
      get '/dashboard'

      expect(last_response.status).to eq(302)
    end

    it 'sends them specifically to /login' do
      get '/dashboard'

      expect(last_response.location).to end_with('/login')
    end

    it 'serves the login page without a session' do
      get '/login'

      expect(last_response.status).to eq(200)
    end

    it 'accepts the configured credentials' do
      log_in

      expect(last_response.location).to end_with('/dashboard')
    end

    it 'rejects a wrong password without starting a session' do
      post '/login', username: ENV.fetch('TWEETX_USER'), password: 'wrong'

      expect(last_response.status).to eq(200)
    end

    it 'keeps protected pages unreachable after a failed login' do
      post '/login', username: ENV.fetch('TWEETX_USER'), password: 'wrong'
      get '/dashboard'

      expect(last_response.status).to eq(302)
    end

    it 'logs out again' do
      log_in
      post '/logout'
      get '/dashboard'

      expect(last_response.status).to eq(302)
    end
  end

  context 'when logged in' do
    before { log_in }

    describe 'GET /dashboard' do
      it 'renders' do
        get '/dashboard'

        expect(last_response.status).to eq(200)
      end

      it 'shows a queued tweet' do
        get '/dashboard'

        expect(last_response.body).to include('Queued')
      end

      it 'still renders when every queued tweet has already been published' do
        write_collection([['aaa1', 'Devtip', 'Old news']])

        get '/dashboard'

        expect(last_response.status).to eq(200)
      end
    end

    describe 'GET /upcoming' do
      it 'renders' do
        get '/upcoming'

        expect(last_response.status).to eq(200)
      end

      it 'filters by category' do
        get '/upcoming', category: 'Ebook'

        expect(last_response.body).not_to include('>Queued<')
      end

      it 'keeps rows matching the category filter' do
        get '/upcoming', category: 'Ebook'

        expect(last_response.body).to include('Also queued')
      end

      it 'searches by text' do
        get '/upcoming', search: 'also'

        expect(last_response.body).to include('Also queued')
      end

      it 'hides a queued tweet whose text already appears in the archive' do
        # /upcoming lists only the queue, so it is the honest place to assert
        # dedup. It matches on text rather than id because the cron job never
        # deletes the row it posted.
        write_collection([['aaa1', 'Devtip', 'Old news']])

        get '/upcoming'

        expect(last_response.body).not_to include('Old news')
      end
    end

    describe 'GET /published' do
      it 'renders the archive' do
        get '/published'

        expect(last_response.body).to include('Old news')
      end
    end

    describe 'GET /new' do
      it 'renders when categories exist' do
        get '/new'

        expect(last_response.status).to eq(200)
      end

      it 'redirects to /categories when none exist' do
        write_categories([])

        get '/new'

        expect(last_response.location).to end_with('/categories')
      end
    end

    describe 'POST /submit' do
      it 'appends one row per category and tweet' do
        post '/submit', tweets: "First\nSecond", categories: %w[Devtip]

        expect(read_rows(collection_path).size).to eq(4)
      end

      it 'stores the submitted text' do
        post '/submit', tweets: 'Brand new', categories: %w[Devtip]

        expect(read_rows(collection_path).map { |row| row['tweet'] }).to include('Brand new')
      end

      it 'gives every new row an id' do
        post '/submit', tweets: 'Brand new', categories: %w[Devtip]

        expect(read_rows(collection_path).map { |row| row['id'] }).to all(match(/\S/))
      end

      it 'rejects a submission with no category' do
        post '/submit', tweets: 'Orphan'

        expect(read_rows(collection_path).map { |row| row['tweet'] }).not_to include('Orphan')
      end

      it 'rejects a submission with no tweet text' do
        post '/submit', tweets: '', categories: %w[Devtip]

        expect(read_rows(collection_path).size).to eq(2)
      end
    end

    describe 'editing a tweet' do
      it 'renders the edit form' do
        get '/edit/aaa1'

        expect(last_response.body).to include('Queued')
      end

      it 'redirects when the id is unknown' do
        get '/edit/nope'

        expect(last_response.status).to eq(302)
      end

      it 'updates the body' do
        post '/update/aaa1', tweet: 'Rewritten', category: 'Devtip'

        expect(read_rows(collection_path).find { |row| row['id'] == 'aaa1' }['tweet']).to eq('Rewritten')
      end

      it 'updates the category' do
        post '/update/aaa1', tweet: 'Queued', category: 'Ebook'

        expect(read_rows(collection_path).find { |row| row['id'] == 'aaa1' }['category']).to eq('Ebook')
      end

      it 'leaves other rows alone' do
        post '/update/aaa1', tweet: 'Rewritten', category: 'Devtip'

        expect(read_rows(collection_path).find { |row| row['id'] == 'bbb2' }['tweet']).to eq('Also queued')
      end
    end

    describe 'GET /delete/:id' do
      it 'removes the row' do
        get '/delete/aaa1'

        expect(read_rows(collection_path).map { |row| row['id'] }).to eq(['bbb2'])
      end

      it 'keeps the header intact' do
        get '/delete/aaa1'

        expect(CSV.read(collection_path).first).to eq(%w[id category tweet])
      end
    end

    describe 'categories' do
      it 'lists them' do
        get '/categories'

        expect(last_response.body).to include('Devtip')
      end

      it 'adds one' do
        post '/categories', category: 'Branding'

        expect(File.read(categories_path)).to include('Branding')
      end

      it 'renames one in the category list' do
        post '/categories/edit/Devtip', new: 'Devtips'

        expect(File.read(categories_path)).to include('Devtips')
      end

      it 'renames it in the queue too' do
        # Otherwise the renamed rows stop matching Scheduler's hour map and that
        # time slot quietly posts nothing.
        post '/categories/edit/Devtip', new: 'Devtips'

        expect(read_rows(collection_path).find { |row| row['id'] == 'aaa1' }['category']).to eq('Devtips')
      end

      it 'deletes one' do
        post '/categories/delete/Ebook'

        expect(File.read(categories_path)).not_to include('Ebook')
      end
    end

    describe 'POST /tweet-now/:id' do
      it 'returns 404 for an unknown id' do
        post '/tweet-now/nope'

        expect(last_response.status).to eq(404)
      end

      it 'explains why in the body' do
        post '/tweet-now/nope'

        expect(JSON.parse(last_response.body)).to include('success' => false)
      end

      # This endpoint is deliberately a simulation in this repo. The specs below
      # exist to keep it honest: it must never claim a post happened and must
      # never touch the datastore. The route comment in app.rb names the exact
      # replacement for going live.
      it 'flags the response as simulated' do
        post '/tweet-now/aaa1'

        expect(JSON.parse(last_response.body)['simulated']).to be(true)
      end

      it 'returns no status URL, because there is no status to link to' do
        post '/tweet-now/aaa1'

        expect(JSON.parse(last_response.body)['url']).to be_nil
      end

      it 'says in plain words that nothing was posted' do
        post '/tweet-now/aaa1'

        expect(JSON.parse(last_response.body)['message']).to include('no tweet was posted')
      end

      it 'returns the formatted preview' do
        post '/tweet-now/aaa1'

        expect(JSON.parse(last_response.body)['preview']).to eq(Scheduler.new.format_tweet('Queued'))
      end

      it 'never calls the X API' do
        post '/tweet-now/aaa1'

        expect(Scheduler.new.instance_variable_get(:@client).posts).to be_empty
      end

      it 'does not archive anything' do
        post '/tweet-now/aaa1'

        expect(read_rows(published_path).map { |row| row['tweet'] }).not_to include('Queued')
      end

      it 'leaves the queue untouched' do
        post '/tweet-now/aaa1'

        expect(read_rows(collection_path).map { |row| row['id'] }).to eq(%w[aaa1 bbb2])
      end
    end
  end
end
