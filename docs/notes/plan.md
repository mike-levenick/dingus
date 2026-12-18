# Dingus plan

## Features (v1)

- ⏸ **Ding tracker panel.** XP/hour (session and recent), time to level,
  "~N more kills" from recent kill XP, rested XP left, quest XP vs kill XP.
  Small movable text panel; mouse only while moving, locks in combat.
- ⏸ **Session recap.** Per level and per session: time, kills, quests, deaths,
  gold earned. Shown at each ding and with `/dingus recap`.
- ⏸ **Ding celebration.** Fanfare, confetti, giant "LEVEL N" (in the spirit of
  SwingHider's fun mode), optional screenshot.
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

Kill XP idea: on `PLAYER_XP_UPDATE`, the XP delta minus any `QUEST_TURNED_IN`
xpReward in the same moment is kill (or exploration) XP.
`CHAT_MSG_COMBAT_XP_GAIN` text can confirm it was a kill, but chat text is
localized, so prefer the numbers.
