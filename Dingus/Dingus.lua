-- Dingus: a leveling companion for WoW Forever (Interface 16001).
-- Planned features and the API notes behind them: docs/notes/plan.md.
--
-- Saved settings: DingusDB is account-wide (display options), DingusCharDB is
-- per character (stats like time per level, kills, deaths).

local addonName, ns = ...

local events = CreateFrame("Frame")
ns.events = events

-- Each event goes to every handler added with
-- ns:RegisterEvent("EVENT", function(self, ...) end), in the order added.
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

SLASH_DINGUS1 = "/dingus"
SlashCmdList.DINGUS = function(msg)
    local cmd = strlower(strtrim(msg or ""))
    if cmd == "" then
        ns:PrintStats()
    elseif cmd == "reset" then
        ns.Tracker:NewSession()
        print("Dingus: started a new session.")
    else
        print("Dingus commands:")
        print("  /dingus - XP pace, time to level and kills to level (also on the XP bar's tooltip)")
        print("  /dingus reset - start a new session")
    end
end
