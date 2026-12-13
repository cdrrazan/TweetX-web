# Changelog

All notable changes to TweetX-web are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
No version has been tagged yet; everything so far lives under `Unreleased`.

## [Unreleased]

### Added

- CI workflow running RuboCop and RSpec on every push and pull request.
- Dependabot for Bundler and GitHub Actions, weekly, minor and patch updates grouped.
- `.ruby-version`, `.editorconfig` and `.gitattributes`.
- Pull request template, issue forms and `CODEOWNERS`.
- `docs/ARCHITECTURE.md` and `docs/CONFIGURATION.md`.

### Fixed

- The CLI's `tweet` command exits non-zero when X rejects a post, so a scheduled job no longer goes green on an API failure.

[Unreleased]: https://github.com/cdrrazan/TweetX-web/commits/main
