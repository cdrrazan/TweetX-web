# Architecture

TweetX-web is a classic-style Sinatra app over a CSV datastore. There is no database, no background worker and no asset build. This page describes how the pieces fit together; [CONFIGURATION.md](CONFIGURATION.md) covers the environment variables.

## Components

```mermaid
flowchart LR
  Browser -->|HTML forms, fetch| App["app.rb<br/>(Sinatra routes + helpers)"]
  App -->|ERB| Views["views/<br/>+ views/partials/"]
  App -->|read / rewrite, relative paths| Data[("data/<br/>tweet_collection.csv<br/>tweet_published.csv<br/>categories.txt")]
  App -->|POST /tweet-now/:id only| Scheduler["lib/tweetx/scheduler.rb<br/>Scheduler"]
  App -.->|helpers| Formatter["lib/tweetx/tweet_formatter.rb<br/>Tweetx::TweetFormatter"]
  Scheduler -.->|include| Formatter
  Scheduler -->|absolute paths from ROOT_DIR| Data
  Scheduler -->|OAuth 1.0a, x gem| X[(X API)]
  CLI["bin/tweetx<br/>Tweetx::CLI (Thor)"] --> Scheduler
```

| Component | File | Role |
|---|---|---|
| Web app | `app.rb` | Every route, the helpers, and session auth. Reads and writes the CSVs itself. |
| Views | `views/*.erb`, `views/partials/` | ERB templates styled with Bootstrap 5 and SweetAlert2 from a CDN. The partials (`_tweet_table`, `_filter`, `_pagination`, `_flash`, `_navbar`, `_back_to_dashboard`) are shared across pages. |
| Formatter | `lib/tweetx/tweet_formatter.rb` | The single copy of `format_tweet`. Registered with `helpers` so views call it bare, and included into `Scheduler`, so the dashboard preview matches what the CLI posts. |
| Scheduler | `lib/tweetx/scheduler.rb` | The only X API client. Picks a tweet for the current hour, posts it and records it. The web app uses it only in `POST /tweet-now/:id`. |
| CLI | `bin/tweetx`, `lib/tweetx/cli.rb` | Vendored from [TweetX](https://github.com/cdrrazan/TweetX), where it is maintained. |
| Rack entry | `config.ru` | `run Sinatra::Application` for `rackup` and Rack servers. |

`lib/tweetx/` and `data/` are shared with the TweetX repo **by copy**, not as a gem or submodule. A fix to shared code has to be applied in both repos.

## Routes

A global `before` filter redirects every request except `/login` to the login page until the session is authenticated.

| Method | Path | What it does |
|---|---|---|
| GET | `/` | Redirects to `/dashboard` or `/login` |
| GET / POST | `/login` | Login form / check `TWEETX_USER` and `TWEETX_PASS` |
| POST | `/logout` | Clears the session |
| GET | `/dashboard` | Latest 6 queued and latest 7 published tweets, with filters |
| GET | `/upcoming` | The whole queue, filtered and paginated (10 per page) |
| GET | `/published` | The archive, newest first, filtered and paginated |
| GET | `/new` | Bulk add form (needs at least one category) |
| POST | `/submit` | Adds every line of the textarea to every selected category |
| POST | `/tweet-now/:id` | **Simulation.** Returns a formatted preview as JSON and posts nothing |
| GET | `/edit/:id` | Edit form for a queued tweet |
| POST | `/update/:id` | Saves an edit |
| GET | `/delete/:id` | Removes a queued tweet |
| GET / POST | `/categories` | List / add categories |
| POST | `/categories/edit/:old` | Renames a category in `categories.txt` and in the queue |
| POST | `/categories/delete/:name` | Removes a category from `categories.txt` |

## Data flow

Every write follows the same pattern: read the whole file, change it in memory, rewrite the whole file. There is no locking, so concurrent writers can lose rows.

```mermaid
sequenceDiagram
  participant U as Browser
  participant A as app.rb
  participant Q as tweet_collection.csv
  participant P as tweet_published.csv
  U->>A: GET /upcoming
  A->>Q: read all rows
  A->>P: read all rows
  A->>A: drop queued rows whose text is already published
  A->>A: apply filters, paginate
  A-->>U: ERB page
```

### The datastore

| File | Headers | Role |
|---|---|---|
| `data/tweet_collection.csv` | `id,category,tweet` | The queue of unpublished tweets |
| `data/tweet_published.csv` | `id,category,tweet,timestamp` | The archive. `id` is the X tweet id, `timestamp` is UTC ISO 8601 |
| `data/categories.txt` | one per line | The category list |

Ids are `SecureRandom.hex(4)` when created from the dashboard and `SecureRandom.uuid` when created by `Scheduler#add_tweet`.

**"Already published" is decided by matching tweet text, not id.** The CLI does not remove the row it posted, so the dashboard filters the queue against the text in the archive.

### Paths

`app.rb` uses **relative** paths (`data/tweet_collection.csv`), so the app only works with the repo root as its working directory. `Scheduler` builds **absolute** paths from `ROOT_DIR`. A change to the CSV shape means editing both, and the specs redirect both sets of constants (`point_web_app_at_fixtures` and `point_scheduler_at_fixtures` in `spec/support/csv_fixtures.rb`).

## Scheduling

`Scheduler#category_for_current_hour` maps the hour in **Asia/Kathmandu** to a category:

| Hours | Category |
|---|---|
| 5–8 | Motivation |
| 9–12 | Devtip |
| 13–16 | Branding |
| 17–20 | Builtwith |
| 21–23 | Ebook |
| 0–4 | none, nothing is posted |

Categories are compared with `==`, so the names in `data/categories.txt` must match these byte for byte. Renaming a category in the dashboard can make a whole time slot post nothing.

## Authentication

A single user, set by `TWEETX_USER` and `TWEETX_PASS`, compared in plaintext. The session is a `Rack::Session::Cookie` signed with `SESSION_SECRET`. "Remember me" re-sets the cookie with a 30-day max age. See [SECURITY.md](../SECURITY.md) before exposing the app beyond `localhost`.

## "Tweet Now" is a simulation

`POST /tweet-now/:id` formats the tweet and returns `simulated: true` with a preview and no URL. It calls no API, appends nothing to the archive and removes nothing from the queue. The route comment in `app.rb` names the exact `Scheduler` calls that would make it real, and `spec/app_spec.rb` fails if someone wires it up.
