-- Run from the repo root: lua5.1 tests/run.lua
-- Exercises the ding tracker against tests/wowstub.lua. Exits non-zero on failure.

package.path = (arg[0]:match("^(.*)/[^/]+$") or ".") .. "/?.lua;" .. package.path
local W = require("wowstub")
local print = print  -- the stub replaces the global one to capture addon output

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL " .. name .. "\n     " .. tostring(err))
    end
end

local function eq(actual, expected, what)
    if actual ~= expected then
        error(("%s: expected %s, got %s"):format(what or "value", tostring(expected), tostring(actual)), 2)
    end
end

local function has(lines, needle)
    for _, line in ipairs(lines) do
        if line:find(needle, 1, true) then return end
    end
    error(("no line contains %q in:\n       %s"):format(needle, table.concat(lines, "\n       ")), 2)
end

local function hasnt(lines, needle)
    for _, line in ipairs(lines) do
        if line:find(needle, 1, true) then error(("unexpected %q in %q"):format(needle, line), 2) end
    end
end

local function stats(ns) return ns.Tracker:Stats() end

test("XP gains count as kills", function()
    local ns = W.Boot()
    W.GainXP(100); W.GainXP(120)
    local s = stats(ns)
    eq(s.kills, 2, "kills"); eq(s.killXP, 220, "kill XP"); eq(s.sessionXP, 220, "session XP")
end)

test("quest turn-in before its XP counts as a quest", function()
    local ns = W.Boot()
    W.Fire("QUEST_TURNED_IN", 123, 300, 50)
    W.GainXP(300)
    local s = stats(ns)
    eq(s.quests, 1, "quests"); eq(s.questXP, 300, "quest XP"); eq(s.kills, 0, "kills")
end)

test("quest turn-in after its XP moves it from kills to quests", function()
    local ns = W.Boot()
    W.GainXP(100)               -- a real kill
    W.Advance(5)
    W.GainXP(300)
    W.Fire("QUEST_TURNED_IN", 123, 300, 50)
    local s = stats(ns)
    eq(s.kills, 1, "kills"); eq(s.killXP, 100, "kill XP")
    eq(s.quests, 1, "quests"); eq(s.questXP, 300, "quest XP")
    eq(s.killBase, 100, "average kill XP")
end)

test("a quest turn-in long after a kill doesn't steal it", function()
    local ns = W.Boot()
    W.GainXP(100)
    W.Advance(10)
    W.Fire("QUEST_TURNED_IN", 123, 300, 50)
    W.Advance(10)
    W.GainXP(80)                -- unrelated kill well after the turn-in
    local s = stats(ns)
    eq(s.kills, 2, "kills"); eq(s.killXP, 180, "kill XP")
    eq(s.quests, 1, "quests (counted even though its XP never arrived)"); eq(s.questXP, 0, "quest XP")
end)

test("a kill and a turn-in in the same moment are told apart by amount", function()
    local ns = W.Boot()
    W.GainXP(200)                               -- kill
    W.Fire("QUEST_TURNED_IN", 1, 500, 0)        -- turn-in right after, XP not here yet
    W.GainXP(500)
    local s = stats(ns)
    eq(s.kills, 1, "kills"); eq(s.killXP, 200, "kill XP"); eq(s.questXP, 500, "quest XP")
end)

test("a kill landing between a turn-in and its XP stays a kill", function()
    local ns = W.Boot()
    W.Fire("QUEST_TURNED_IN", 1, 500, 0)
    W.GainXP(90)                                -- kill XP arrives first
    W.GainXP(500)                               -- then the quest's
    local s = stats(ns)
    eq(s.kills, 1, "kills"); eq(s.killXP, 90, "kill XP"); eq(s.questXP, 500, "quest XP")
end)

test("quests with no XP still count", function()
    local ns = W.Boot()
    W.Fire("QUEST_TURNED_IN", 9, 0, 0)
    eq(stats(ns).quests, 1, "quests")
end)

test("leveling up counts the XP across both levels", function()
    local ns = W.Boot({ xp = 950, max = 1000 })
    W.GainXP(100)
    eq(W.level, 11, "level"); eq(W.xp, 50, "xp in new level")
    eq(stats(ns).sessionXP, 100, "session XP")
end)

test("rested bonus is left out of the per-kill average", function()
    local ns = W.Boot({ rested = 500 })
    W.GainXP(200, 100)          -- 100 base + 100 rested bonus
    local s = stats(ns)
    eq(s.killXP, 200, "kill XP"); eq(s.killBase, 100, "base kill XP")
end)

test("rested drop reported after the XP update still counts as bonus", function()
    local ns = W.Boot({ rested = 500 })
    W.GainXP(200)
    W.rested = 400
    W.Fire("UPDATE_EXHAUSTION")
    eq(stats(ns).killBase, 100, "base kill XP")
end)

test("resting in an inn doesn't change kill averages", function()
    local ns = W.Boot({ rested = 0 })
    W.GainXP(100)
    W.Advance(60)
    W.rested = 300
    W.Fire("UPDATE_EXHAUSTION")
    W.GainXP(100)
    eq(stats(ns).killBase, 100, "base kill XP")
end)

test("kills to level accounts for rested XP running out", function()
    local K = W.Boot().Tracker.KillsNeeded
    eq(K(1000, 0, 100), 10, "no rested")
    eq(K(1000, 300, 100), 7, "3 doubled kills then 4 plain")
    eq(K(1000, 5000, 100), 5, "rested lasts the whole level")
    eq(K(0, 0, 100), 0, "nothing left")
end)

test("rates and time to level", function()
    local ns = W.Boot({ xp = 0, max = 10000 })
    for _ = 1, 10 do
        W.Advance(60)
        W.GainXP(100)
    end
    -- 1000 XP in 10 minutes = 6000 XP/hour; 9000 to go = 1.5 hours.
    local s = stats(ns)
    eq(math.floor(s.sessionRate + 0.5), 6000, "session rate")
    eq(math.floor(s.recentRate + 0.5), 6000, "recent rate")
    eq(math.floor(s.timeToLevel + 0.5), 5400, "time to level (s)")
    eq(s.killsToLevel, 90, "kills to level")
end)

test("recent rate drops old gains; time to level uses it", function()
    local ns = W.Boot({ xp = 0, max = 100000 })
    W.Advance(60); W.GainXP(9000)      -- a big early burst
    W.Advance(30 * 60)
    for _ = 1, 15 do W.Advance(60); W.GainXP(100) end
    local s = stats(ns)
    eq(math.floor(s.recentRate + 0.5), 6000, "recent rate (last 15 min)")
    if not (s.sessionRate > s.recentRate) then error("session rate should include the early burst") end
    eq(math.floor(s.timeToLevel + 0.5), math.floor((100000 - 10500) / 6000 * 3600 + 0.5), "time to level")
end)

test("no rate until a minute has passed", function()
    local ns = W.Boot()
    W.GainXP(100)
    eq(stats(ns).sessionRate, nil, "session rate")
    has(W.Hover(W.xpBar), "XP per hour | waiting for XP")
end)

test("/reload keeps the session", function()
    local ns = W.Boot()
    W.Advance(120); W.GainXP(100)
    W.Fire("PLAYER_LOGOUT")
    local saved = DingusCharDB
    W.Advance(20)
    ns = W.Boot({ saved = saved, clock = W.clock, xp = W.xp })
    local s = stats(ns)
    eq(s.kills, 1, "kills"); eq(s.sessionXP, 100, "session XP")
    eq(s.elapsed, 120, "elapsed (time logged out not counted)")
    W.GainXP(50)
    eq(stats(ns).sessionXP, 150, "session XP after reload")
end)

test("a long break starts a new session", function()
    W.Boot()
    W.Advance(120); W.GainXP(100)
    W.Fire("PLAYER_LOGOUT")
    local saved = DingusCharDB
    local ns = W.Boot({ saved = saved, clock = W.clock + 3600, xp = W.xp })
    eq(stats(ns).kills, 0, "kills")
end)

test("a bad XP reading at login is replaced once the world loads", function()
    W.xp = 0
    local ns = W.Boot({ xp = 0 })   -- login reads 0 XP...
    W.xp = 700                      -- ...but the character really has 700
    W.Fire("PLAYER_ENTERING_WORLD", true, false)
    W.GainXP(100)
    eq(stats(ns).sessionXP, 100, "session XP")
end)

test("/dingus reset starts a new session", function()
    local ns = W.Boot()
    W.GainXP(100)
    W.Slash("reset")
    eq(stats(ns).kills, 0, "kills")
end)

test("hovering the XP bar adds lines under the stock tooltip", function()
    W.Boot({ xp = 0, max = 10000, rested = 2500 })
    for _ = 1, 10 do W.Advance(60); W.GainXP(200, 100) end
    W.Fire("QUEST_TURNED_IN", 1, 500, 0); W.GainXP(500)
    local lines = W.Hover(W.xpBar)
    eq(lines[1], "XP: stock line", "stock line kept first")
    eq(lines[2], " ", "spacer")
    has(lines, "XP per hour | 15,000")
    has(lines, "Time to level | 30m")
    has(lines, "Kills to level | ~")
    has(lines, "Rested XP | 1,500")
    has(lines, "Session | 10m, 10 kills, 1 quest")
    has(lines, "Kill / quest XP | 2,000 / 500")
    hasnt(lines, "(session")
end)

test("the rested pip shows the same lines", function()
    W.Boot()
    has(W.Hover(W.xpBar.ExhaustionTick), "Session | ")
end)

test("session average appears once the session outgrows the recent window", function()
    W.Boot({ xp = 0, max = 100000 })
    for _ = 1, 20 do W.Advance(60); W.GainXP(100) end
    has(W.Hover(W.xpBar), "(session 6,000)")
end)

test("nothing added when XP is turned off", function()
    W.Boot()
    W.xpDisabled = true
    local lines = W.Hover(W.xpBar)
    eq(#lines, 1, "only the stock line")
end)

test("/dingus prints the stats", function()
    W.Boot({ xp = 250, max = 1000 })
    local out = W.Slash("")
    has(out, "Dingus: level 10, 250 / 1,000 XP.")
    has(out, "Session: ")
    hasnt(out, "Couldn't find the XP bar")
end)

test("/dingus says so when the XP bar isn't found", function()
    W.Boot({ noXPBar = true })
    has(W.Slash(""), "Couldn't find the XP bar")
end)

test("leveling up plays the celebration, then it goes away", function()
    local ns = W.Boot()
    W.Fire("PLAYER_LEVEL_UP", 11)
    local c = ns.Celebration
    eq(c:IsPlaying(), true, "playing")
    eq(c.shownLevel, 11, "level shown")
    eq(#W.sounds, 1, "one fanfare sound"); eq(W.sounds[1], 878, "quest complete sound")
    W.Advance(3.9, 0.05)
    eq(c:IsPlaying(), true, "still playing just before the end")
    W.Advance(0.2, 0.05)
    eq(c:IsPlaying(), false, "gone after 4 seconds")
    eq(#W.sounds, 1, "no more sounds")
end)

test("celebrate off: leveling up shows nothing", function()
    local ns = W.Boot()
    W.Slash("celebrate off")
    eq(DingusDB.celebrate, false, "saved")
    W.Fire("PLAYER_LEVEL_UP", 11)
    eq(ns.Celebration:IsPlaying(), false, "playing")
    W.Slash("celebrate on")
    W.Fire("PLAYER_LEVEL_UP", 12)
    eq(ns.Celebration:IsPlaying(), true, "playing after turning it back on")
end)

test("the setting survives a reload", function()
    W.Boot()
    W.Slash("celebrate off")
    local ns = W.Boot({ savedDB = DingusDB })
    W.Fire("PLAYER_LEVEL_UP", 11)
    eq(ns.Celebration:IsPlaying(), false, "playing")
end)

test("screenshots: off by default, one second in when on", function()
    W.Boot()
    W.Fire("PLAYER_LEVEL_UP", 11)
    W.Advance(5, 0.1)
    eq(W.screenshots, 0, "screenshots while off")
    W.Slash("screenshot on")
    W.Fire("PLAYER_LEVEL_UP", 12)
    W.Advance(0.9, 0.1)
    eq(W.screenshots, 0, "not yet")
    W.Advance(0.2, 0.1)
    eq(W.screenshots, 1, "taken")
end)

test("/dingus ding previews at the current level without a screenshot", function()
    local ns = W.Boot({ level = 33 })
    W.Slash("screenshot on")
    W.Slash("ding")
    eq(ns.Celebration:IsPlaying(), true, "playing")
    eq(ns.Celebration.shownLevel, 33, "level shown")
    W.Advance(5, 0.1)
    eq(W.screenshots, 0, "screenshots")
end)

test("a second level-up mid-celebration restarts it", function()
    local ns = W.Boot()
    W.Fire("PLAYER_LEVEL_UP", 11)
    W.Advance(3, 0.1)
    W.Fire("PLAYER_LEVEL_UP", 12)
    W.Advance(3, 0.1)
    eq(ns.Celebration:IsPlaying(), true, "still playing 3s after the second")
    eq(ns.Celebration.shownLevel, 12, "level shown")
end)

test("/dingus help lists the new commands", function()
    W.Boot()
    local out = W.Slash("help")
    has(out, "/dingus ding"); has(out, "/dingus fun on|off")
end)

test("normal style by default: one sound, no flash", function()
    local ns = W.Boot()
    W.Fire("PLAYER_LEVEL_UP", 11)
    eq(ns.Celebration.shownFun, false, "fun")
    W.Advance(4.5, 0.05)
    eq(#W.sounds, 1, "sounds")
end)

test("fun mode: full fanfare, lasts longer, setting is saved", function()
    local ns = W.Boot()
    has(W.Slash("fun on"), "fun mode (an over-the-top celebration) on")
    eq(DingusDB.fun, true, "saved")
    W.Fire("PLAYER_LEVEL_UP", 11)
    eq(ns.Celebration.shownFun, true, "fun")
    eq(W.sounds[1], 8959, "raid warning first")
    W.Advance(4.5, 0.05)
    eq(#W.sounds, 4, "four sounds")
    eq(ns.Celebration:IsPlaying(), true, "still playing at 4.5s")
    W.Advance(0.6, 0.05)
    eq(ns.Celebration:IsPlaying(), false, "gone after 5s")
end)

test("fun mode off again goes back to normal; preview follows the setting", function()
    local ns = W.Boot()
    W.Slash("fun on")
    W.Slash("ding")
    eq(ns.Celebration.shownFun, true, "fun preview")
    W.Slash("fun off")
    W.Slash("ding")
    eq(ns.Celebration.shownFun, false, "normal preview")
end)

print(("%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
