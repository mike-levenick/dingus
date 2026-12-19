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

local function OnOff(value, setting, label)
    if value == "on" or value == "off" then
        ns.db[setting] = value == "on"
    end
    print(("Dingus: %s %s."):format(label, ns.db[setting] and "on" or "off"))
end

SLASH_DINGUS1 = "/dingus"
SlashCmdList.DINGUS = function(msg)
    local cmd, arg = strlower(strtrim(msg or "")):match("^(%S*)%s*(.-)$")
    if cmd == "" then
        ns:PrintStats()
    elseif cmd == "reset" then
        ns.Tracker:NewSession()
        print("Dingus: started a new session.")
    elseif cmd == "ding" then
        ns.Celebration:Play(UnitLevel("player"), true)
    elseif cmd == "celebrate" then
        if ns.db.celebrate == nil then ns.db.celebrate = true end
        OnOff(arg, "celebrate", "level-up celebration")
    elseif cmd == "fun" then
        OnOff(arg, "fun", "fun mode (an over-the-top celebration)")
    elseif cmd == "screenshot" then
        OnOff(arg, "screenshot", "screenshot at each level-up")
    else
        print("Dingus commands:")
        print("  /dingus - XP pace, time to level and kills to level (also on the XP bar's tooltip)")
        print("  /dingus reset - start a new session")
        print("  /dingus ding - preview the level-up celebration")
        print("  /dingus celebrate on|off - the level-up celebration (on by default)")
        print("  /dingus fun on|off - make the celebration completely over the top (off by default)")
        print("  /dingus screenshot on|off - take a screenshot at each level-up (off by default)")
    end
end
