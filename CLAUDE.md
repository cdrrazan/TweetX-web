# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

TweetX-web — the **web dashboard half** of the project: a single-file Sinatra app over a CSV datastore. No database, no test suite.

The repo also vendors the CLI (`bin/tweetx`, `lib/tweetx/cli.rb`), which is maintained separately in the **TweetX** repository. The two share `lib/tweetx/` and `data/` by copy, not by dependency, so a fix here usually needs porting there.

## Commands

```bash
bundle install                       # deps (Ruby 3.2.2 pinned in Gemfile)

ruby app.rb                          # dashboard on http://localhost:4567
bundle exec rackup                   # alternative, via config.ru

bundle exec ruby bin/tweetx preview  # vendored CLI; see the TweetX repo

bundle exec rspec                    # 126 examples
bundle exec rspec spec/app_spec.rb:42  # one file, or one example by line
bundle exec rubocop                  # clean; -a autocorrects
```

Both `rspec` and `rubocop` are clean on `main`. Keep them that way.

`.bundle/config` is **gitignored, not committed** — `bundle install` gets every group by default. Set `BUNDLE_WITHOUT=development:test` in a deployment environment instead. Don't commit that file: Bundler ranks the local config file above environment variables, so a checked-in `BUNDLE_WITHOUT` silently overrides whatever the environment asks for, and CI tooling that writes to it (`ruby/setup-ruby` sets `path` and `deployment`) leaves the working tree dirty.

`SESSION_SECRET` must be at least 64 characters or Rack refuses to boot — `ruby -rsecurerandom -e 'puts SecureRandom.hex(64)'`.

### Testing notes

Two invariants the suite depends on — break either and specs will quietly start writing to real data or hitting the network:

- **`spec/spec_helper.rb` assigns env vars before any app file loads.** Sinatra reads `RACK_ENV` at load time, `app.rb` builds its session middleware from `SESSION_SECRET` at load time, and `dotenv` does not override variables that are already set — so this is also what stops a real `.env` from putting live X credentials in front of the suite. `X::Client.new` is stubbed globally as well.
- **`CsvFixtures` must redirect both sets of file constants.** `Scheduler` resolves data paths absolutely from `ROOT_DIR`; `app.rb` resolves them relatively. `point_scheduler_at_fixtures` and `point_web_app_at_fixtures` exist separately for that reason, and `POST /tweet-now/:id` needs both because the route builds a `Scheduler`.

## Architecture

- **`app.rb`** — the whole web app: routes, helpers, session auth. Reads and writes the CSVs itself using **relative** paths (`data/tweet_collection.csv`), so it only works with CWD at the repo root.
- **`lib/tweetx/scheduler.rb`** — `Scheduler`, the only X API client. Uses **absolute** paths from `ROOT_DIR`. The web app touches it only in `POST /tweet-now/:id`.
- **`lib/tweetx/tweet_formatter.rb`** — `Tweetx::TweetFormatter`, the single copy of `format_tweet`. Registered via `helpers` in `app.rb` so views call it bare, and `include`d into `Scheduler`.
- **`views/`** — ERB + Bootstrap 5 from CDN. Partials in `views/partials/` (`_tweet_table`, `_filter`, `_pagination`, `_flash`, `_navbar`) are shared across dashboard/upcoming/published.

`app.rb` reimplements CSV reading rather than reusing `Scheduler`'s, and uses relative paths where `Scheduler` uses absolute ones — a CSV shape change means editing both.

### "Tweet Now" is a simulation

`POST /tweet-now/:id` deliberately does **not** post. It returns `simulated: true` with a message and preview and no URL; `_tweet_table.erb` branches on that flag and shows an informational dialog rather than a success one. Nothing is written to `tweet_published.csv` and nothing is removed from the queue.

`Scheduler` already implements everything needed to go live — `post_tweet_and_get_id_url`, `send_to_published`, `remove_from_tweet_collection`. The route comment names the exact replacement. Don't "fix" the simulation into real posting without asking; it's the safe default for anyone cloning this.

`spec/app_spec.rb` holds it to that: the response must be flagged `simulated`, carry no URL, say plainly that nothing was posted, call no API, and leave both CSVs untouched. Those specs fail loudly if someone wires it up for real, which is the point.

The private bundle (`cdrrazan/RTweet`) posts for real on this route. That divergence is deliberate.

### Datastore

Plain CSV under `data/`, committed to git:

| File | Headers | Role |
|---|---|---|
| `tweet_collection.csv` | `id,category,tweet` | queue of unpublished tweets |
| `tweet_published.csv` | `id,category,tweet,timestamp` | archive; `id` is the X tweet ID, `timestamp` is UTC ISO8601 |
| `categories.txt` | newline-delimited | category list |

Every mutation is read-all → modify-in-memory → rewrite-whole-file. No locking. `id` is `SecureRandom.hex(4)` in `app.rb` but `SecureRandom.uuid` in `Scheduler#add_tweet`.

"Already published" is decided by **matching tweet text**, not by ID — `/dashboard` and `/upcoming` filter the queue against published text. The column holding body text is `tweet` everywhere; if you see `row['text']` in `Scheduler`, it's a regression that silently breaks dedup.

### Scheduling

`Scheduler#category_for_current_hour` maps the hour in **Asia/Kathmandu** (hardcoded in `my_timezone`) to a category:

```
5–8 Motivation | 9–12 Devtip | 13–16 Branding | 17–20 Builtwith | 21–23 Ebook
```

Compared with `==`, so these must match `data/categories.txt` byte for byte. Hours 0–4 map to `nil`.

### Auth

Single hardcoded user: `TWEETX_USER` / `TWEETX_PASS` compared in plaintext in `POST /login`. A global `before` filter redirects everything except `/login`. Session is a `Rack::Session::Cookie` signed with `SESSION_SECRET`; "remember me" re-sets the cookie with a 30-day max-age.

`views/login.erb` prefills `admin` / `password` in the form as a demo convenience — deliberate, added in "fix: Bring back default login creds prefill". Anyone deploying this publicly needs to remove it.

## Environment

`.env` is gitignored; `.env.sample` is the template and lists every var actually read. Only the four OAuth 1.0a values reach the X API; `X_USERNAME` builds status URLs, `SESSION_SECRET` signs the cookie, and the bearer/client vars are unused.
