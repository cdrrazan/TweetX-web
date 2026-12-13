# Contributing to TweetX-web

Thanks for taking a look. TweetX-web is the Sinatra dashboard half of TweetX: a
single-file web app over a CSV datastore, for queueing and reviewing tweets.
Keeping it small and readable is a feature, so the most useful contributions are
usually fixes and sharp edges smoothed, rather than new subsystems.

By participating you agree to abide by the [Code of Conduct](CODE_OF_CONDUCT.md).

## Getting set up

```bash
git clone https://github.com/cdrrazan/TweetX-web.git
cd TweetX-web
bundle install          # Ruby 3.2.2, pinned in .ruby-version and the Gemfile

cp .env.sample .env     # then fill it in

ruby app.rb             # http://localhost:4567
bundle exec rackup      # same thing, via config.ru
```

`SESSION_SECRET` must be at least 64 characters or Rack refuses to boot:

```bash
ruby -rsecurerandom -e 'puts SecureRandom.hex(64)'
```

Every environment variable is described in
[docs/CONFIGURATION.md](docs/CONFIGURATION.md), and
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) explains how the pieces fit.

You do **not** need real X credentials to work on the dashboard. The suite never
touches the network, and `POST /tweet-now/:id` is a simulation here.

**The app only works with the repo root as the working directory.** `app.rb`
reads `data/tweet_collection.csv` and friends by relative path. `Scheduler` uses
absolute paths instead, which is a real inconsistency and a fine thing to fix.

## Running the checks

```bash
bundle exec rspec       # the suite
bundle exec rubocop     # lint; -a to autocorrect
```

Both should be clean before you open a pull request.

To run a single file or a single example:

```bash
bundle exec rspec spec/app_spec.rb
bundle exec rspec spec/app_spec.rb:42
```

## Things worth knowing before you change anything

**"Tweet Now" is a simulation on purpose.** `POST /tweet-now/:id` returns
`simulated: true`, calls no API and writes nothing. This is the safe default for
anyone cloning the repo. Please do not turn it into real posting in a PR — the
route comment names the exact change for people who want it, and there are specs
holding the simulation honest.

**Specs must never write to `data/`.** `app.rb` and `Scheduler` resolve their
file paths differently — relative and absolute — so a spec has to redirect
*both* sets of constants. `CsvFixtures` provides `point_web_app_at_fixtures` and
`point_scheduler_at_fixtures` for exactly this. Skip either and the suite
rewrites the real tweet queue.

**The CSV column holding tweet text is `tweet`.** Not `text`. Reading
`row['text']` returns `nil` rather than raising, so getting it wrong breaks
deduplication silently.

**Category strings are compared with `==`.** The hour-to-category map in
`Scheduler#category_for_current_hour` must match `data/categories.txt` byte for
byte. Renaming a category in the dashboard can therefore make a whole time slot
post nothing, with no error.

**"Already published" means matching text, not matching id.** The CLI never
deletes the row it posted, so the dashboard filters the queue against published
text instead.

**`views/login.erb` prefills demo credentials.** That is deliberate for local
use and documented in [SECURITY.md](SECURITY.md). If you are hardening the app
for deployment, that is a good place to start — but please raise it as an issue
first, since removing it changes the out-of-the-box experience.

## The CLI lives elsewhere

This repo vendors `bin/tweetx` and `lib/tweetx/` for convenience, but the CLI is
maintained in [TweetX](https://github.com/cdrrazan/TweetX). The two share
`lib/tweetx/` and `data/` **by copy, not by dependency** — no gem, no submodule.
A fix to shared code needs applying in both by hand. If your patch touches
`lib/tweetx/`, say so in the PR and it will be ported.

## Code style and naming

RuboCop (with `rubocop-rspec`) is the style guide; its config is in
`.rubocop.yml`, and `.editorconfig` covers whitespace for everything else.
`bundle exec rubocop -a` applies the safe autocorrections.

- `snake_case` for methods, variables and file names
- `CamelCase` for classes and modules
- `SCREAMING_SNAKE_CASE` for constants
- Predicate methods end in `?` (`logged_in?`, `valid_tweet?`)
- Document public methods with YARD tags (`@param`, `@return`)
- Comments explain *why*, not *what*

Route paths, CSV headers and environment variable names are part of the
interface. Don't rename them in a cleanup PR.

## Pull requests

- Branch off `main`. Please don't commit to `main` directly.
- Name the branch `type/short-description`, e.g. `fix/category-rename-dedup`,
  where `type` is the Conventional Commit type.
- Use [Conventional Commits](https://www.conventionalcommits.org/): `feat:`,
  `fix:`, `chore:`, `docs:`, `refactor:`, `test:`, `style:`, `ci:`, `build:`.
  One concern per commit.
- Explain **why** in the description, not just what. The diff already says what.
  The pull request template has a checklist; please fill it in.
- Add a spec for behaviour changes and bug fixes.
- Add a line under `Unreleased` in [CHANGELOG.md](CHANGELOG.md) for anything a
  user would notice.
- Keep `bundle exec rspec` and `bundle exec rubocop` clean. CI runs both on
  every pull request.

## Reporting bugs

Open an issue with what you ran, what you expected, and what happened. For
anything scheduling-related, include the hour and timezone.

Security issues go through [SECURITY.md](SECURITY.md) instead, not the issue
tracker.
