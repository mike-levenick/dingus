-- Shows the ding tracker's numbers under the stock XP bar's own tooltip, so
-- there's no extra frame on screen. /dingus prints the same lines to chat.

local _, ns = ...

local floor = math.floor

local function Num(n)
    return BreakUpLargeNumbers(floor(n + 0.5))
end

local function Duration(seconds)
    if seconds < 30 then return "<1m" end
    local minutes = floor(seconds / 60 + 0.5)
    local h, m = floor(minutes / 60), minutes % 60
    if h >= 100 then return "100h+" end
    if h > 0 then return ("%dh %dm"):format(h, m) end
    return ("%dm"):format(m)
end

local function Plural(n, word)
    return ("%d %s%s"):format(n, word, n == 1 and "" or "s")
end

-- Returns { {label, value}, ... }, or nil when there's nothing to show
-- (session not started, XP turned off, or max level).
function ns:StatLines()
    if not ns.Tracker:IsStarted() or IsXPUserDisabled() or UnitXPMax("player") <= 0 then
        return nil
    end
    local s = ns.Tracker:Stats()
    local lines = {}
    local function Add(label, value) table.insert(lines, { label, value }) end

    if s.recentRate then
        local rate = Num(s.recentRate)
        -- Until the session is longer than the recent window, both are the same number.
        if s.elapsed > ns.Tracker.RECENT_WINDOW then
            rate = ("%s (session %s)"):format(rate, Num(s.sessionRate))
        end
        Add("XP per hour", rate)
        Add("Time to level", Duration(s.timeToLevel))
    else
        Add("XP per hour", "waiting for XP")
    end
    if s.killsToLevel then
        Add("Kills to level", "~" .. Num(s.killsToLevel))
    end
    if s.rested > 0 then
        Add("Rested XP", Num(s.rested))
    end
    Add("Session", ("%s, %s, %s"):format(Duration(s.elapsed),
        Plural(s.kills, "kill"), Plural(s.quests, "quest")))
    if s.sessionXP > 0 then
        Add("Kill / quest XP", ("%s / %s"):format(Num(s.killXP), Num(s.questXP)))
    end
    return lines
end

local function AddToTooltip()
    local lines = ns:StatLines()
    if not lines then return end
    local tooltip = GameTooltip
    if tooltip:IsShown() and tooltip:IsOwned(UIParent) then
        -- The stock tooltip (XP and rest state) is up: add below it.
        tooltip:AddLine(" ")
    else
        GameTooltip_SetDefaultAnchor(tooltip, UIParent)
    end
    local lr, lg, lb = NORMAL_FONT_COLOR:GetRGB()
    local vr, vg, vb = HIGHLIGHT_FONT_COLOR:GetRGB()
    for _, line in ipairs(lines) do
        tooltip:AddDoubleLine(line[1], line[2], lr, lg, lb, vr, vg, vb)
    end
    tooltip:Show()
end

-- The XP bar lives in each status bar container (there are two, and the XP bar
-- can sit in either). Its rested-XP pip has a tooltip of its own, so hook that
-- too.
local hooked = {}
local function HookXPBars()
    local manager = StatusTrackingBarManager
    if not (manager and manager.barContainers and StatusTrackingBarInfo) then return end
    local index = StatusTrackingBarInfo.BarsEnum.Experience
    for _, container in ipairs(manager.barContainers) do
        local bar = container.bars and container.bars[index]
        if bar and not hooked[bar] then
            hooked[bar] = true
            bar:HookScript("OnEnter", AddToTooltip)
            if bar.ExhaustionTick then bar.ExhaustionTick:HookScript("OnEnter", AddToTooltip) end
        end
    end
end

function ns:IsXPBarHooked()
    return next(hooked) ~= nil
end

ns:RegisterEvent("PLAYER_LOGIN", HookXPBars)
ns:RegisterEvent("ADDON_LOADED", function(_, name)
    if name == "Blizzard_StatusTrackingBar" then HookXPBars() end
end)

function ns:PrintStats()
    local lines = self:StatLines()
    if not lines then
        print("Dingus: nothing to track (max level or XP turned off).")
        return
    end
    print(("Dingus: level %d, %s / %s XP."):format(UnitLevel("player"),
        Num(UnitXP("player")), Num(UnitXPMax("player"))))
    for _, line in ipairs(lines) do
        print(("  %s: %s"):format(line[1], line[2]))
    end
    if not self:IsXPBarHooked() then
        print("  (Couldn't find the XP bar, so these only show here.)")
    end
end
