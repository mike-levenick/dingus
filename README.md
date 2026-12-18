# Dingus

A leveling companion for World of Warcraft Forever (Interface 16001), for every
class. Work in progress.

Planned (see [docs/notes/plan.md](docs/notes/plan.md)):

- **Ding tracker**: XP per hour, time to level, "about N more kills" at your
  recent kill XP, rested XP, quest vs. kill XP. A small movable panel, no XP
  bar replacement required.
- **Session recap**: time on the level, kills, quests, deaths, gold, at every
  ding and on demand.
- **Ding celebration**: an over-the-top level-up moment, with an optional
  screenshot.
- **Stream stats**: an on-screen death, level and gold counter.

## Use

- `/dingus` shows your level, XP and rested XP.

## Install (dev)

```
ln -s "$(pwd)/Dingus" "/Applications/World of Warcraft/_forever_/Interface/AddOns/Dingus"
```

Fully restart the game once (new addon folders are only discovered at launch).
After that, `/reload` picks up Lua changes.

## Releasing

Push a `vX.Y.Z` tag on `main`; `.github/workflows/release.yml` builds the zip,
creates a GitHub release and uploads to CurseForge. Steps, including the
one-time CurseForge setup: [docs/notes/curseforge-release.md](docs/notes/curseforge-release.md).
