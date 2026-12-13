# CLAUDE.md

Project instructions for Claude Code. Follow everything here unless Rajan says otherwise in the session. Keep this file short and current: when a command or convention changes, update it in the same commit. Personal, uncommitted overrides go in `CLAUDE.local.md` (gitignored).

*Standard sections come from `~/.claude/templates/CLAUDE.md`; the repo-specific sections (from "What this is" to "Environment") are this repo's own.*

## Project

- **Name:** TweetX-web
- **What it is:** the Sinatra dashboard for the TweetX tweet scheduler: queue, categorise and review tweets over a CSV datastore
- **Repo:** `cdrrazan/TweetX-web` · **Visibility:** public
- **Stack:** Ruby 3.2.2 · Sinatra 4.1 (classic style) · Rack 3.1 · ERB + Bootstrap 5 (CDN) · CSV datastore · RSpec · RuboCop
- **Live / demo:** https://tweetx.app.rsynk.com
- **Author:** Rajan Bhattarai (@cdrrazan) · github@rajan.dev
- **Tickets:** GitHub issues

## What this is

TweetX-web — the **web dashboard half** of the project: a single-file Sinatra app over a CSV datastore. No database; an RSpec suite and RuboCop run in CI.

The repo also vendors the CLI (`bin/tweetx`, `lib/tweetx/cli.rb`), which is maintained separately in the **TweetX** repository. The two share `lib/tweetx/` and `data/` by copy, not by dependency, so a fix here usually needs porting there.

## Commands

```bash
bundle install                       # deps (Ruby 3.2.2, pinned in .ruby-version and Gemfile)

ruby app.rb                          # dashboard on http://localhost:4567
bundle exec rackup                   # alternative, via config.ru

bundle exec ruby bin/tweetx preview  # vendored CLI; see the TweetX repo

bundle exec rspec                    # 144 examples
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

## How to work in this repo

1. **TDD with RSpec.** Write the failing spec first, then the implementation, then refactor. No feature or bug fix lands without a spec.
2. **Before finishing any task:** `bundle exec rspec` passes, `bundle exec rubocop` is clean, and docs are updated (README, `docs/`, CHANGELOG `Unreleased`, `.env.sample`) if behaviour, config or commands changed.
3. **Commit only when Rajan asks**, then in small, atomic Conventional Commits (`feat:` `fix:` `refactor:` `test:` `docs:` `style:` `chore:` `build:` `ci:` `perf:`), one concern per commit. If Rajan says "don't commit", "I'll commit" or "review only", leave changes unstaged and hand back suggested commit messages.
4. **Branches:** base is `develop` if it exists on origin, else `main`. Never commit directly to `develop` or `main` unless Rajan says "commit to main". Branch name `type/TICKET-desc`, or `type/desc` with no ticket. Push and PRs need Rajan's OK. Never force-push, never merge a PR.
5. **Shared code:** a change to `lib/tweetx/` or `data/` needs porting to the TweetX repo by hand. Say so in the PR.
6. **Ask before:** adding a dependency, changing the CSV shape, changing routes or env var names, or any architectural change (including moving `app.rb` to modular `Sinatra::Base`).
7. **Don't guess.** If context is missing, ask. Never invent URLs, credentials, version history or features in docs.

## Code standards

- **Naming:** `snake_case` methods/variables/files · `CamelCase` classes/modules · `SCREAMING_SNAKE_CASE` constants · predicates end in `?` · dangerous methods end in `!`.
- **YARD** on every class, module and public method: summary line, `@param`, `@return`, `@raise`, and `@example` for non-obvious public APIs.
- **Inline comments explain *why*, not *what*.** No noise comments, no commented-out code. Update comments in the same commit as the code.
- **Sinatra:** `config.ru` is the Rack entry point. No Rails conventions or files. `app.rb` is classic style (`Sinatra::Application`), not modular `Sinatra::Base`; the specs depend on that, so leave it unless Rajan asks for the refactor.
- **Ruby:** stdlib first, minimal dependencies. Explicit over clever.
- Secrets live in ENV, loaded from the gitignored `.env`. Every key the code reads belongs in `.env.sample` and `docs/CONFIGURATION.md`.

## Required repo files

Keep these present and accurate: `README.md`, `LICENSE` (MIT), `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md`, `CHANGELOG.md` (Keep a Changelog, add to `Unreleased` as you go), `.github/PULL_REQUEST_TEMPLATE.md`, `.github/ISSUE_TEMPLATE/`, `.github/CODEOWNERS`, `.github/workflows/ci.yml` (RuboCop + RSpec), `.github/dependabot.yml`, `.editorconfig`, `.gitignore`, `.gitattributes`, `.ruby-version`, `.env.sample`, `docs/ARCHITECTURE.md`, `docs/CONFIGURATION.md`.

## Definition of done

- [ ] Specs written first and passing
- [ ] RuboCop clean
- [ ] Public methods/classes documented (YARD)
- [ ] README / `docs/` / `.env.sample` updated if behaviour, config or commands changed
- [ ] `CHANGELOG.md` `Unreleased` entry for user-facing changes
- [ ] Atomic Conventional Commits, no secrets committed
- [ ] CI green

## Never

- Commit secrets or `.env`
- Turn the "Tweet Now" simulation into real posting without asking
- Force-push, or commit directly to `develop` / `main` (unless Rajan explicitly says "commit to main")
- Mix unrelated changes in one commit
- Add dependencies without asking
- Write placeholder images, fake badges, or invented docs content
- Rename routes, CSV headers, env vars or CLI commands without explicit approval
- Start, stop or restart the app, servers or background processes unless asked
