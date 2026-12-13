# 🐦 TweetX-web

_— The dashboard half of your Developer-First Tweet Automation Toolkit_

[![CI](https://github.com/cdrrazan/TweetX-web/actions/workflows/ci.yml/badge.svg)](https://github.com/cdrrazan/TweetX-web/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Ruby](https://img.shields.io/badge/ruby-3.2.2-CC342D?logo=ruby&logoColor=white)](.ruby-version)
[![Sinatra](https://img.shields.io/badge/sinatra-4.1-000000)](https://sinatrarb.com)

**TweetX-web** is a small Sinatra dashboard for the [TweetX](https://github.com/cdrrazan/TweetX) tweet scheduler. Write tweets, sort them into categories, browse what's queued, and see what has already gone out — all backed by plain CSV files.

> ✅ One file of Ruby, Bootstrap from a CDN, and a CSV datastore. No database, no build step.

This repo is the **dashboard**. The CLI that actually posts lives in [TweetX](https://github.com/cdrrazan/TweetX) — see [Two repos, one tool](#-two-repos-one-tool) below.

## 📑 Contents

- [What it does](#-what-it-does)
- [Getting started](#-getting-started)
- [Tests and linting](#-tests-and-linting)
- ["Tweet Now" does not post](#%EF%B8%8F-tweet-now-does-not-post)
- [Before you deploy this anywhere](#-before-you-deploy-this-anywhere)
- [How it fits together](#-how-it-fits-together)
- [The datastore](#-the-datastore)
- [Layout](#-layout)
- [Two repos, one tool](#-two-repos-one-tool)
- [Built with](#-built-with)
- [Documentation](#-documentation)
- [Contributing](#-contributing)

## 💡 What it does

- ✍️ Add tweets in bulk, assigned to one or more categories
- 📋 Browse the queue and the published archive, with filters for category, ID and text
- 🔍 Preview the exact formatting a tweet will get before it posts
- 📋 Copy a formatted tweet to the clipboard
- 🗂 Manage the category list — add, rename, delete
- 🔐 Session-based login for a single user

## 🚀 Getting started

```bash
git clone https://github.com/cdrrazan/TweetX-web.git
cd TweetX-web
bundle install            # Ruby 3.2.2, pinned in the Gemfile

cp .env.sample .env       # then fill it in

ruby app.rb               # http://localhost:4567
bundle exec rackup        # same thing, via config.ru
```

Two things will stop you booting if you skip them:

**`SESSION_SECRET` must be at least 64 characters.** Rack refuses to start otherwise:

```bash
ruby -rsecurerandom -e 'puts SecureRandom.hex(64)'
```

**Run it from the repo root.** `app.rb` reads `data/tweet_collection.csv` by relative path, so it only works with the repository root as your working directory.

Set `TWEETX_USER` and `TWEETX_PASS` to whatever you want to log in with. Every variable is described in [docs/CONFIGURATION.md](docs/CONFIGURATION.md).

## 🧪 Tests and linting

```bash
bundle exec rspec       # 144 examples
bundle exec rubocop     # -a to autocorrect
```

Both are clean on `main`, and [CI](.github/workflows/ci.yml) runs them on every push and pull request. The suite never touches the network and never writes to `data/` — the X client is stubbed globally and the CSV paths are redirected to a temp directory for every example.

## ⚠️ "Tweet Now" does not post

The Tweet button in the dashboard is **deliberately a simulation** in this repo. It formats the tweet, returns a preview, and tells you plainly that nothing was sent. No API call, nothing written to the archive, nothing removed from the queue.

This is the safe default for anyone cloning the project. Everything needed to make it real is already in `Scheduler`, and the comment on `POST /tweet-now/:id` names the exact lines to swap in.

Before you do that, please read [SECURITY.md](SECURITY.md). This app was written for `localhost` single-user use, and wiring up real posting means an endpoint that publishes to a live account sits behind a plaintext password check with no CSRF protection.

## 🔐 Before you deploy this anywhere

Short version: don't, without reading [SECURITY.md](SECURITY.md) first.

The login form ships with `admin` / `password` prefilled as a local convenience. Authentication is a plaintext `==` against two environment variables, with no rate limiting. There's no CSRF protection, and deletion happens over `GET`. These are documented, accepted properties of a personal tool — not a threat model for the public internet.

## 🧭 How it fits together

```mermaid
flowchart LR
  Browser --> App["app.rb<br/>Sinatra routes"]
  App --> Views["views/ (ERB)"]
  App -->|read / rewrite| Data[("data/*.csv")]
  App -->|Tweet Now preview only| Scheduler["lib/tweetx/scheduler.rb"]
  CLI["bin/tweetx"] --> Scheduler
  Scheduler --> Data
  Scheduler -->|posts| X[(X API)]
```

The dashboard edits the queue; the CLI (run from the [TweetX](https://github.com/cdrrazan/TweetX) repo's scheduled job) does the posting. More detail, including every route, in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## 🗂 The datastore

Plain CSV under `data/`, committed to git:

| File | Columns | Role |
|---|---|---|
| `tweet_collection.csv` | `id,category,tweet` | the queue |
| `tweet_published.csv` | `id,category,tweet,timestamp` | the archive; `id` is the X tweet ID |
| `categories.txt` | one per line | category list |

Every mutation rewrites the whole file, with no locking. "Already published" is decided by **matching tweet text**, not by ID, because the CLI never deletes the row it posted.

Category names are compared with `==` against the scheduler's hour map, so renaming a category here can quietly make a whole time slot post nothing.

## 📂 Layout

```
TweetX-web/
├── app.rb                         # the entire web app: routes, helpers, auth
├── config.ru                      # rack entry point
├── views/                         # ERB + Bootstrap 5, partials in views/partials/
├── lib/tweetx/scheduler.rb        # vendored from TweetX; the only X API client
├── lib/tweetx/tweet_formatter.rb  # shared by the dashboard and the CLI
├── bin/tweetx                     # vendored CLI
├── data/                          # the CSV datastore
├── docs/                          # architecture and configuration
├── spec/                          # RSpec suite
└── .github/                       # CI, Dependabot, issue and PR templates
```

## 🧩 Two repos, one tool

| Repo | What it is |
|---|---|
| **TweetX-web** (here) | the dashboard |
| [TweetX](https://github.com/cdrrazan/TweetX) | the CLI and scheduler that actually posts, plus the GitHub Actions workflow |

They share `lib/tweetx/` and `data/` **by copy, not by dependency** — no gem, no submodule. A fix to shared code needs applying in both.

## 📦 Built with

| | Version |
|---|---|
| Ruby | 3.2.2 |
| [Sinatra](https://sinatrarb.com) + sinatra-contrib | 4.1.1 |
| Rack / rackup / WEBrick | 3.1.13 / 2.2.1 / 1.9.1 |
| [x](https://github.com/sferik/x-ruby) (X API client) | 0.15.2 |
| Thor (CLI) | 1.3.2 |
| Bootstrap · Bootstrap Icons · SweetAlert2 (CDN) | 5.3.2 · 1.11.3 · 11 |
| RSpec · RuboCop · rubocop-rspec | 3.13 · 1.88 · 3.10 |

## 📚 Documentation

| Doc | What's in it |
|---|---|
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Components, routes, data flow, scheduling |
| [docs/CONFIGURATION.md](docs/CONFIGURATION.md) | Every environment variable, and what's fixed in code |
| [CHANGELOG.md](CHANGELOG.md) | What changed |
| [SECURITY.md](SECURITY.md) | Reporting, and what to know before deploying |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Setup, conventions and the sharp edges |

## 🙌 Contributing

Pull requests welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first — it covers setup and the handful of things here that break silently rather than loudly. Everyone participating is expected to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

Found a security issue? Please don't open an issue — see [SECURITY.md](SECURITY.md).

## 📘 Ideas for later

Thread support · tweet analytics · AI-assisted drafting · multi-user roles

## 👨‍💻 Created by

[Rajan Bhattarai](https://github.com/cdrrazan) — Ruby developer, product hacker, open-source enthusiast.

## 📜 License

[MIT](LICENSE) — free for personal and commercial use.

> ⭐ Star the project if it helps you.
