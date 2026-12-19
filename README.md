# Dingus

A leveling companion for World of Warcraft Forever (Interface 16001), for every
class. Work in progress.

Planned (see [docs/notes/plan.md](docs/notes/plan.md)):

- ✅ **Ding tracker**: XP per hour, time to level, "about N more kills" at your
  recent kill XP, rested XP, quest vs. kill XP. Added to the stock XP bar's
  tooltip, so there's nothing extra on screen.
- **Session recap**: time on the level, kills, quests, deaths, gold, at every
  ding and on demand.
- ✅ **Ding celebration**: a short, festive level-up moment (gold "DING!",
  confetti, a fanfare), with an optional screenshot.
- **Stream stats**: an on-screen death, level and gold counter.

## Use

- Hover the XP bar: below the usual XP and rested lines, Dingus adds XP per
  hour, time to level, kills to level, rested XP left and this session's kills
  and quests.
- `/dingus` prints the same numbers to chat.
- `/dingus reset` starts a new session. Sessions otherwise survive `/reload`
  and logouts shorter than 15 minutes.
- Level up: a gold "DING!" and "LEVEL N" with confetti and a fanfare for a
  few seconds. `/dingus ding` previews it; `/dingus celebrate off` turns it
  off; `/dingus screenshot on` also takes a screenshot at each level-up.
- `/dingus fun on`: fun mode. The celebration goes completely over the top
  (rainbow wobbling text, pop-up words, a screen flash, a fuller fanfare).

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
