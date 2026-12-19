-- A tiny stand-in for the parts of the WoW API that Dingus uses, so the addon
-- files can run under plain Lua 5.1 in CI. Not a game: just enough to fire
-- events, move the clock and read what ended up on the tooltip.

local W = {}

local ADDON_DIR = (arg and arg[0] and arg[0]:match("^(.*)/tests/") or ".") .. "/Dingus/"

local function TocFiles()
    local files = {}
    for line in io.lines(ADDON_DIR .. "Dingus.toc") do
        if line:match("%.lua$") then table.insert(files, line) end
    end
    return files
end

-- Any method a test doesn't care about (SetPoint, SetFont, ...) is a no-op.
-- WoW methods are capitalized; other fields stay nil, like on a real frame.
local Widget = {}
local function NoOp() end
Widget.__index = function(_, key)
    if Widget[key] then return Widget[key] end
    if type(key) == "string" and key:match("^%u") then return NoOp end
end
function Widget:Show() self.shown = true end
function Widget:Hide() self.shown = false end
function Widget:IsShown() return self.shown end
function Widget:SetText(text) self.text = text end
function Widget:GetText() return self.text end
function Widget:SetAlpha(a) self.alpha = a end
function Widget:GetWidth() return 1920 end
function Widget:GetHeight() return 1080 end
function Widget:CreateTexture() return setmetatable({ shown = true }, Widget) end
function Widget:CreateFontString() return setmetatable({ shown = true }, Widget) end

local function NewFrame()
    local f = setmetatable({ events = {}, scripts = {}, hooks = {}, shown = true }, Widget)
    function f:RegisterEvent(e) self.events[e] = true end
    function f:SetScript(name, fn) self.scripts[name] = fn end
    function f:HookScript(name, fn)
        self.hooks[name] = self.hooks[name] or {}
        table.insert(self.hooks[name], fn)
    end
    table.insert(W.frames, f)
    return f
end

local function NewTooltip()
    local t = { lines = {}, shown = false }
    function t:SetOwner(owner) self.owner, self.lines, self.shown = owner, {}, false end
    function t:IsOwned(owner) return self.owner == owner end
    function t:IsShown() return self.shown end
    function t:AddLine(text) table.insert(self.lines, text) end
    function t:AddDoubleLine(l, r) table.insert(self.lines, l .. " | " .. r) end
    function t:Show() self.shown = true end
    function t:Hide() self.shown = false end
    return t
end

local function Color() return { GetRGB = function() return 1, 1, 1 end } end

-- Start a fresh game session: new globals, addon files loaded, ADDON_LOADED
-- and PLAYER_LOGIN fired. opts: xp, max, level, rested, clock, noXPBar,
-- saved (DingusCharDB from a previous boot) and savedDB (DingusDB).
function W.Boot(opts)
    opts = opts or {}
    W.frames = {}
    W.printed = {}
    W.clock = opts.clock or 100000
    W.xp, W.max, W.level, W.rested = opts.xp or 0, opts.max or 1000, opts.level or 10, opts.rested or 0
    W.xpDisabled = false

    time = function() return math.floor(W.clock) end
    GetTime = function() return W.clock end
    UnitXP = function() return W.xp end
    UnitXPMax = function() return W.max end
    UnitLevel = function() return W.level end
    GetXPExhaustion = function() return W.rested > 0 and W.rested or nil end
    IsXPUserDisabled = function() return W.xpDisabled end
    BreakUpLargeNumbers = function(n)
        local s = tostring(n)
        while true do
            local k
            s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
            if k == 0 then return s end
        end
    end
    strlower, strtrim = string.lower, function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
    print = function(s) table.insert(W.printed, s) end
    CreateFrame = NewFrame
    SlashCmdList = {}
    NORMAL_FONT_COLOR, HIGHLIGHT_FONT_COLOR = Color(), Color()
    UIParent = {}
    GameTooltip = NewTooltip()
    GameTooltip_SetDefaultAnchor = function(tooltip, parent) tooltip:SetOwner(parent) end
    StatusTrackingBarInfo = { BarsEnum = { Experience = 4 } }
    W.xpBar = NewFrame()
    W.xpBar.ExhaustionTick = NewFrame()
    StatusTrackingBarManager = { barContainers = { { bars = {} }, { bars = { [4] = W.xpBar } } } }
    if opts.noXPBar then StatusTrackingBarManager.barContainers[2].bars = {} end
    DingusDB, DingusCharDB = opts.savedDB, opts.saved

    W.sounds, W.screenshots, W.timers = {}, 0, {}
    PlaySound = function(id) table.insert(W.sounds, id) end
    Screenshot = function() W.screenshots = W.screenshots + 1 end
    C_Timer = { After = function(delay, fn) table.insert(W.timers, { at = W.clock + delay, fn = fn }) end }
    UnitClass = function() return "Druid", "DRUID" end
    RAID_CLASS_COLORS = { DRUID = { r = 1, g = 0.49, b = 0.04 } }
    unpack = unpack or table.unpack

    W.ns = {}
    for _, file in ipairs(TocFiles()) do
        local chunk = assert(loadfile(ADDON_DIR .. file))
        chunk("Dingus", W.ns)
    end
    W.Fire("ADDON_LOADED", "Dingus")
    W.Fire("PLAYER_LOGIN")
    return W.ns
end

function W.Fire(event, ...)
    for _, f in ipairs(W.frames) do
        if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
    end
end

-- Move the clock, running due C_Timer callbacks and, every `step` seconds,
-- the OnUpdate of each shown frame.
function W.Advance(seconds, step)
    step = step or seconds
    local target = W.clock + seconds
    while W.clock < target - 1e-9 do
        local dt = math.min(step, target - W.clock)
        W.clock = W.clock + dt
        for i = #W.timers, 1, -1 do
            local t = W.timers[i]
            if t.at <= W.clock then table.remove(W.timers, i); t.fn() end
        end
        for _, f in ipairs(W.frames) do
            if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, dt) end
        end
    end
end

-- Gain XP the way the game reports it: XP (and maybe rested) change, then
-- PLAYER_XP_UPDATE. Rolls over into the next level with a bigger bar.
function W.GainXP(amount, restedSpent)
    W.xp = W.xp + amount
    if W.xp >= W.max then
        W.xp, W.level, W.max = W.xp - W.max, W.level + 1, W.max + 200
    end
    if restedSpent then W.rested = W.rested - restedSpent end
    W.Fire("PLAYER_XP_UPDATE", "player")
end

-- Mouse over a frame: the stock OnEnter shows its tooltip, then hooks run.
function W.Hover(frame)
    GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
    GameTooltip:AddLine("XP: stock line")
    GameTooltip:Show()
    for _, fn in ipairs(frame.hooks.OnEnter or {}) do fn(frame) end
    return GameTooltip.lines
end

function W.Slash(msg) SlashCmdList.DINGUS(msg) return W.printed end

return W
