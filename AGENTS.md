# Agent Instructions

## No code comments

This repo enforces its own policy on itself: never write comments in F# source, including `///` doc comments. Encode knowledge in names, types, tests, docs, or commit messages. The only exempt comments are machine-read directives (baseline prefix `fsharpanalyzer:`), generated-file markers, and shebangs. `./scripts/smoke-test.sh` runs the analyzer against this repo's own source and must report zero violations.

## Releases

Merging to `main` is the release. The `publish` job runs `scripts/release.sh`, which publishes the next patch version to NuGet and creates its `v*` tag when the shipped files changed. Never push a `v*` tag or run `dotnet nuget push` by hand. For a minor or major release, raise `<Version>` in `src/NoCommentsAnalyzer/NoCommentsAnalyzer.fsproj` in the PR. A new file or directory that changes the package's contents goes into the `shipped` list in `scripts/release.sh`. See the README's Releases section.

## Agent skills

### Issue tracker

Issues are tracked in this repo's GitHub Issues, using the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

The five default triage labels are used as-is (`needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root. See `docs/agents/domain.md`.
