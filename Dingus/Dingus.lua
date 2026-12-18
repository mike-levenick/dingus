-- Dingus: a leveling companion for WoW Forever (Interface 16001).
-- Planned features and the API notes behind them: docs/notes/plan.md.
--
-- Saved settings: DingusDB is account-wide (display options), DingusCharDB is
-- per character (stats like time per level, kills, deaths).

local addonName, ns = ...

local events = CreateFrame("Frame")
ns.events = events

-- Each event goes to ns:EVENT_NAME(...), so feature files can add handlers with
-- ns:RegisterEvent("EVENT", function(self, ...) end).
local handlers = {}
events:SetScript("OnEvent", function(_, event, ...)
    for _, handler in ipairs(handlers[event]) do handler(ns, ...) end
end)

function ns:RegisterEvent(event, handler)
    if not handlers[event] then
        handlers[event] = {}
        events:RegisterEvent(event)
    end
    table.insert(handlers[event], handler)
end

ns:RegisterEvent("ADDON_LOADED", function(self, name)
    if name ~= addonName then return end
    DingusDB = DingusDB or {}
    DingusCharDB = DingusCharDB or {}
    self.db, self.char = DingusDB, DingusCharDB
end)

local function Status()
    local xp, maxXP = UnitXP("player"), UnitXPMax("player")
    local rested = GetXPExhaustion() or 0
    print(("Dingus: level %d, %d / %d XP (%.1f%%), %d rested."):format(
        UnitLevel("player"), xp, maxXP, maxXP > 0 and xp / maxXP * 100 or 0, rested))
end

SLASH_DINGUS1 = "/dingus"
SlashCmdList.DINGUS = function(msg)
    local cmd = strlower(strtrim(msg or ""))
    if cmd == "" then
        Status()
    else
        print("Dingus: /dingus shows your level and XP. More soon.")
    end
end
