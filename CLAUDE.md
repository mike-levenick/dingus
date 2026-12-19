# Dingus

World of Warcraft Forever addon (Interface 16001, game type "camelot").
The addon code is in `Dingus/`; the game loads it through a symlink in
`/Applications/World of Warcraft/_forever_/Interface/AddOns/`.

## Repo rules

- `main` is protected by a ruleset: every change goes through a PR, squash
  merge only, CI ("Build & Test") must pass on an up-to-date branch, no force
  push, no bypass. Work on a branch, open a PR, merge with
  `gh pr merge --squash --delete-branch` once CI passes.
- Commit as `12515543+mike-levenick@users.noreply.github.com` (set in this
  repo's git config), never a personal address. The repo is public.
- CI and releases run on GitHub-hosted runners only. Never point a workflow at
  the self-hosted runner.
- Releases: push a `vX.Y.Z` tag on `main`; see `docs/notes/curseforge-release.md`.
  Add a `CHANGELOG.md` section first.

## WoW Forever API notes

- Blizzard's Forever UI source: the `forever` branch of
  github.com/Gethe/wow-ui-source. Check function and event docs in
  `Interface/AddOns/Blizzard_APIDocumentationGenerated/` (sparse clone).
- The client has the "secret values" system: functions marked `Secret...` can
  return values addons can't do math on. Guard with `issecretvalue(v)`.
- `COMBAT_LOG_EVENT_UNFILTERED` is restricted for addons.
- Addons can't cast, shapeshift or otherwise act for the player (protected
  actions need a key press). Show information and reminders instead.
- Frames in the middle of the screen should ignore the mouse except while
  being moved, and should refuse to move or lock themselves in combat.

## Testing

No game in CI. `luac -p` checks syntax, and `lua5.1 tests/run.lua` runs the
addon files (loaded in `Dingus.toc` order) under a small stub of the WoW API in
`tests/wowstub.lua`. Extend the stub when new code needs more of the API. Say
when something hasn't been tested in game.
