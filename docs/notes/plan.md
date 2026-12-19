# Dingus plan

## Features (v1)

- ✅ **Ding tracker.** XP/hour (last 15 minutes, plus session average), time
  to level, "~N more kills" from the last 10 kills, rested XP left, quest XP vs
  kill XP. Shown in the stock XP bar's tooltip instead of a panel (the user's
  call, 2026-12-18), and with `/dingus`. Merged after an in-game check.
- ⏸ **Session recap.** Per level and per session: time, kills, quests, deaths,
  gold earned. Shown at each ding and with `/dingus recap`.
- ⏳ **Ding celebration.** Gold "DING!" and "LEVEL N" spring in, confetti
  from the bottom corners (gold, white, class color), one fanfare sound, fades
  after 4 seconds; optional screenshot. Festive, not obnoxious: the user asked
  for less than SwingHider's fun mode (no flash, pop-up words or rainbow).
  Then asked for a Dingus fun mode too: `/dingus fun on` switches to an
  over-the-top style (rainbow wobbling DING!, pop-up words, a joke, two screen
  flashes, a four-sound fanfare, rainbow confetti). `/dingus ding` previews
  whichever style is on. Built and unit-tested; waiting on an in-game
  check.
- ⏸ **Stream stats.** Optional on-screen death / level / gold counter.

## API notes (checked against the Forever UI source, 2026-12-18)

Available to addons, not marked secret or restricted:

- `UnitXP`, `UnitXPMax`, `GetXPExhaustion` (rested), `UnitLevel`, `GetMoney`,
  `Screenshot`, `RequestTimePlayed`.
- Events: `PLAYER_XP_UPDATE`, `PLAYER_LEVEL_UP` (level + stat deltas),
  `QUEST_TURNED_IN` (questID, xpReward, moneyReward), `PLAYER_MONEY`,
  `PLAYER_DEAD`, `TIME_PLAYED_MSG` (total and this-level time),
  `CHAT_MSG_COMBAT_XP_GAIN`, `UPDATE_EXHAUSTION`.

Not available: `COMBAT_LOG_EVENT_UNFILTERED` is restricted for addons on this
client, so kills are counted from XP gains that aren't quest turn-ins, not
from the combat log.

How the ding tracker tells kills from quests (Dingus/Tracker.lua): every XP
gain is a kill unless a `QUEST_TURNED_IN` with a matching xpReward arrives
within a second of it, in either order. `CHAT_MSG_COMBAT_XP_GAIN` isn't used:
its text is localized and isn't marked NeverSecret, so it may be secret.

Rested XP: assumed to be spent one for one as kill bonus XP (as on the
original client), so a kill's base XP is its gain minus the drop in
`GetXPExhaustion()`. Kills to level then assumes kills are doubled until the
rested pool runs out. Not yet checked in game.

The stock XP bar (Blizzard_StatusTrackingBar): `StatusTrackingBarManager`
has two containers in `.barContainers`; each has the XP bar at
`.bars[StatusTrackingBarInfo.BarsEnum.Experience]`. Its OnEnter shows the
stock tooltip on `GameTooltip` (XP and rest state), and its rested pip
(`.ExhaustionTick`) has its own OnEnter. Dingus hooks both and adds lines.
