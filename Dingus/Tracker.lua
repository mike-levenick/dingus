-- Ding tracker: watches XP gains and works out XP per hour, time to level and
-- kills to level.
--
-- The combat log is off limits to addons on this client, so kills are counted
-- from XP gains: any gain that isn't a quest turn-in counts as a kill.
-- (Exploration XP gets counted as a kill too; it's rare enough not to matter.)
--
-- The session is saved per character, so /reload or a short logout picks up
-- where it left off.

local _, ns = ...

local Tracker = {}
ns.Tracker = Tracker

local RECENT_WINDOW = 15 * 60  -- seconds of gains behind "recent" XP per hour
Tracker.RECENT_WINDOW = RECENT_WINDOW
local KILL_SAMPLES = 10        -- recent kills averaged for "kills to level"
local SESSION_GAP = 15 * 60    -- logged out longer than this: start a new session
local PAIR_WINDOW = 1          -- seconds; a quest turn-in and an XP gain this close are the same thing
local MIN_ELAPSED = 60         -- seconds before showing a rate

local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local session      -- saved in DingusCharDB.session
local last         -- XP, max XP, level and rested XP at the last update
local lastKill     -- { at = GetTime(), sample = <kill sample> }, for late corrections
local pendingQuest -- { at = GetTime(), xp = reward } for a turn-in whose XP hasn't arrived yet

-- A quest's XP gain should match its xpReward; allow a little slack in case
-- the client rounds or adds a bonus, but not so much that a kill fits.
local function MatchesReward(gain, reward)
    return math.abs(gain - reward) <= math.max(1, reward * 0.1)
end

local function Snapshot()
    return {
        xp = UnitXP("player"),
        max = UnitXPMax("player"),
        level = UnitLevel("player"),
        rested = GetXPExhaustion() or 0,
    }
end

function Tracker:NewSession()
    session = {
        start = time(),
        lastSeen = time(),
        xp = 0,
        kills = 0, killXP = 0,
        quests = 0, questXP = 0,
        gains = {},        -- { t = time(), xp = n }, pruned to RECENT_WINDOW
        killSamples = {},  -- { xp = gained, base = without rested bonus }, last KILL_SAMPLES kills
    }
    ns.char.session = session
    last = Snapshot()
    lastKill, pendingQuest = nil, nil
end

-- Pick up the saved session if the character was only gone briefly (a
-- /reload, a quick relog); otherwise start fresh.
function Tracker:Start()
    local saved = ns.char.session
    local now = time()
    if saved and saved.lastSeen and now - saved.lastSeen <= SESSION_GAP then
        session = saved
        -- Don't count the time spent logged out.
        session.start = session.start + (now - session.lastSeen)
        session.lastSeen = now
        last = Snapshot()
    else
        self:NewSession()
    end
end

function Tracker:IsStarted()
    return session ~= nil
end

local function AddKill(xp, base)
    session.kills = session.kills + 1
    session.killXP = session.killXP + xp
    local sample = { xp = xp, base = base }
    table.insert(session.killSamples, sample)
    while #session.killSamples > KILL_SAMPLES do
        table.remove(session.killSamples, 1)
    end
    return sample
end

local function UndoKill(sample)
    session.kills = session.kills - 1
    session.killXP = session.killXP - sample.xp
    for i, s in ipairs(session.killSamples) do
        if s == sample then
            table.remove(session.killSamples, i)
            break
        end
    end
end

local function AddQuestXP(xp)
    session.questXP = session.questXP + xp
end

function Tracker:OnXPUpdate()
    if not session then return end
    local now = Snapshot()
    local delta
    if now.xp < last.xp then
        -- Leveled up: the rest of the old level plus what's in the new one.
        delta = (last.max - last.xp) + now.xp
    else
        delta = now.xp - last.xp
    end

    -- Rested XP is spent one for one as bonus XP on kills, and the bonus is
    -- never more than the kill's own XP.
    local bonus = min(max(last.rested - now.rested, 0), floor(delta / 2))
    last = now
    if delta <= 0 then return end

    local t = GetTime()
    if pendingQuest and t - pendingQuest.at <= PAIR_WINDOW and MatchesReward(delta, pendingQuest.xp) then
        AddQuestXP(delta)
        pendingQuest, lastKill = nil, nil
    else
        lastKill = { at = t, sample = AddKill(delta, delta - bonus) }
    end

    session.xp = session.xp + delta
    table.insert(session.gains, { t = time(), xp = delta })
    session.lastSeen = time()
end

-- The turn-in event and the XP update can come in either order, so pair them
-- up by time and amount.
function Tracker:OnQuestTurnedIn(xpReward)
    if not session then return end
    session.quests = session.quests + 1
    if not xpReward or xpReward <= 0 then return end
    local t = GetTime()
    if lastKill and t - lastKill.at <= PAIR_WINDOW and MatchesReward(lastKill.sample.xp, xpReward) then
        UndoKill(lastKill.sample)
        AddQuestXP(lastKill.sample.xp)
        lastKill = nil
    else
        pendingQuest = { at = t, xp = xpReward }
    end
end

-- If the rested pool drops just after a kill's XP arrived, that drop was the
-- kill's rested bonus.
function Tracker:OnRestedUpdate()
    if not session then return end
    local rested = GetXPExhaustion() or 0
    local drop = last.rested - rested
    if drop > 0 and lastKill and GetTime() - lastKill.at <= PAIR_WINDOW then
        local sample = lastKill.sample
        local bonusSoFar = sample.xp - sample.base
        drop = min(drop, floor(sample.xp / 2) - bonusSoFar)
        if drop > 0 then sample.base = sample.base - drop end
    end
    last.rested = rested
end

function Tracker:OnLogout()
    if session then session.lastSeen = time() end
end

-- Kills needed to earn `remaining` XP at `base` XP per kill, when rested XP
-- doubles each kill until the `rested` pool runs out.
function Tracker.KillsNeeded(remaining, rested, base)
    if remaining <= 0 then return 0 end
    if base <= 0 then return nil end
    return max(ceil(remaining / (2 * base)), ceil((remaining - rested) / base))
end

-- Everything the tooltip and /dingus show. Fields are nil when there isn't
-- enough data yet.
function Tracker:Stats()
    if not session then return nil end
    local now = time()
    local elapsed = now - session.start
    local xp, maxXP = UnitXP("player"), UnitXPMax("player")
    local rested = GetXPExhaustion() or 0
    local remaining = maxXP - xp

    local gains, recentXP = session.gains, 0
    while gains[1] and now - gains[1].t > RECENT_WINDOW do
        table.remove(gains, 1)
    end
    for _, gain in ipairs(gains) do recentXP = recentXP + gain.xp end

    local stats = {
        elapsed = elapsed,
        sessionXP = session.xp,
        kills = session.kills, killXP = session.killXP,
        quests = session.quests, questXP = session.questXP,
        rested = rested,
        remaining = remaining,
    }

    if elapsed >= MIN_ELAPSED and session.xp > 0 then
        stats.sessionRate = session.xp / elapsed * 3600
        local window = min(elapsed, RECENT_WINDOW)
        stats.recentRate = recentXP / window * 3600
        -- Recent pace is what matters for "when will I ding"; fall back to the
        -- whole session after a break with no recent XP.
        local rate = stats.recentRate > 0 and stats.recentRate or stats.sessionRate
        stats.timeToLevel = remaining / rate * 3600
    end

    local n, baseSum = #session.killSamples, 0
    for _, sample in ipairs(session.killSamples) do baseSum = baseSum + sample.base end
    if n > 0 then
        stats.killBase = baseSum / n
        stats.killsToLevel = Tracker.KillsNeeded(remaining, rested, stats.killBase)
    end
    return stats
end

ns:RegisterEvent("PLAYER_LOGIN", function() Tracker:Start() end)
-- XP can read as 0 for a moment at login; take a fresh reading once the world
-- is loaded so the first gain isn't measured from a bad starting point.
ns:RegisterEvent("PLAYER_ENTERING_WORLD", function()
    if session then last = Snapshot() end
end)
ns:RegisterEvent("PLAYER_XP_UPDATE", function(_, unit)
    if unit == nil or unit == "player" then Tracker:OnXPUpdate() end
end)
ns:RegisterEvent("QUEST_TURNED_IN", function(_, _, xpReward) Tracker:OnQuestTurnedIn(xpReward) end)
ns:RegisterEvent("UPDATE_EXHAUSTION", function() Tracker:OnRestedUpdate() end)
ns:RegisterEvent("PLAYER_LOGOUT", function() Tracker:OnLogout() end)
