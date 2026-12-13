# Configuration

TweetX-web is configured entirely through environment variables. `dotenv` loads them from a `.env` file in the repo root; copy `.env.sample` to `.env` to start. `.env` is gitignored.

Variables already set in the environment win over `.env`: `dotenv` does not override them.

## Environment variables

| Variable | Required | Read by | What it does |
|---|---|---|---|
| `SESSION_SECRET` | **Yes** | `app.rb` | Signs the session cookie. Must be at least 64 characters or Rack refuses to boot. Generate one with `ruby -rsecurerandom -e 'puts SecureRandom.hex(64)'`. |
| `TWEETX_USER` | **Yes** | `app.rb` (`POST /login`) | The dashboard username. |
| `TWEETX_PASS` | **Yes** | `app.rb` (`POST /login`) | The dashboard password, compared in plaintext. |
| `X_API_KEY` | For posting | `Scheduler` | OAuth 1.0a consumer key of your X app. |
| `X_API_KEY_SECRET` | For posting | `Scheduler` | OAuth 1.0a consumer secret. |
| `X_ACCESS_TOKEN` | For posting | `Scheduler` | OAuth 1.0a user access token. |
| `X_ACCESS_TOKEN_SECRET` | For posting | `Scheduler` | OAuth 1.0a user access token secret. |
| `X_USERNAME` | No | `Scheduler#post_tweet_and_get_id_url` | Your X handle, used to build status URLs. |

None of these have defaults: an unset variable is `nil`.

The dashboard runs without any X credentials, because "Tweet Now" is a simulation in this repo and never calls the API. The four `X_*` OAuth values are only needed by the vendored CLI (`bin/tweetx tweet`), which refuses to post and names the missing variable if any of them is blank. All four must come from the same X app, and the access token pair must be regenerated after any change to the app's permissions.

## Fixed settings

These are in the code, not in configuration:

| Setting | Value | Where |
|---|---|---|
| Port | `4567` (Sinatra's default) | `ruby app.rb` |
| Scheduling timezone | `Asia/Kathmandu` | `Scheduler#my_timezone` |
| Hour → category map | see [ARCHITECTURE.md](ARCHITECTURE.md#scheduling) | `Scheduler#category_for_current_hour` |
| Page size | 10 | `paginate` helper in `app.rb` |
| "Remember me" lifetime | 30 days | `POST /login` |
| Data directory | `data/` | constants in `app.rb` and `Scheduler` |

## Bundler groups

RSpec, rack-test and RuboCop are in the `development` and `test` groups. A deployment can skip them:

```bash
BUNDLE_WITHOUT=development:test bundle install
```

Set this in the environment, not in a committed `.bundle/config`: Bundler ranks the local config file above environment variables.
