## Summary

<!-- What does this change, and why? The diff already shows what; explain the why. -->

## Type of change

- [ ] `fix` — bug fix
- [ ] `feat` — new feature
- [ ] `refactor` — no behaviour change
- [ ] `docs` — documentation only
- [ ] `chore` / `build` / `ci` — tooling, config, dependencies
- [ ] `test` — specs only

## Checklist

- [ ] `bundle exec rspec` passes
- [ ] `bundle exec rubocop` is clean
- [ ] Specs added or updated for behaviour changes and bug fixes
- [ ] Docs updated if behaviour, config or commands changed (README, `docs/`, `.env.sample`)
- [ ] `CHANGELOG.md` has an `Unreleased` entry for user-facing changes
- [ ] Touches `lib/tweetx/` or `data/`? Noted here so it can be ported to [TweetX](https://github.com/cdrrazan/TweetX)
- [ ] "Tweet Now" is still a simulation (`POST /tweet-now/:id` posts nothing)
