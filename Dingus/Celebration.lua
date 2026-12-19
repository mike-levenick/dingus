-- Ding celebration: when you level, "DING!" and "LEVEL N" spring in over the
-- middle of the screen with confetti and a fanfare, then fade out after a few
-- seconds. Optionally takes a screenshot.
--
-- Two styles:
-- - Normal (default): festive, not obnoxious. Gold text, confetti in gold,
--   white and your class color, one sound on top of the game's own.
-- - Fun mode (/dingus fun on): deliberately over the top, in the spirit of
--   SwingHider's fun mode. Rainbow wobbling "DING!", pop-up words, a joke, a
--   screen flash, a fuller fanfare and rainbow confetti, including a burst out
--   of "DING!" itself. The flash fires twice, half a second apart (well under
--   3 per second), and sits under the rest of the UI.
--
-- Everything ignores the mouse and nothing can be moved, so it never eats a
-- click, even mid-fight. The OnUpdate only runs while it's showing.
--
-- /dingus ding previews it. /dingus celebrate on|off, /dingus fun on|off and
-- /dingus screenshot on|off are the settings (account-wide).

local _, ns = ...

local Celebration = {}
ns.Celebration = Celebration

local WHITE = "Interface\\Buttons\\WHITE8X8"
local FONTS = { "Fonts\\SKURRI.TTF", "Fonts\\MORPHEUS.TTF", "Fonts\\FRIZQT__.TTF", "Fonts\\ARIALN.TTF" }

local FADE = 1              -- the last second fades out
local INTRO = 0.45          -- the text springs in over this long
local SCREENSHOT_DELAY = 1  -- seconds in, so the text and confetti are on screen

-- Sound kit IDs: 878 quest complete, 8959 raid warning, 120 coins.
local STYLES = {
    normal = {
        duration = 4,
        corner = 30,      -- confetti from each bottom corner
        burst = 0,        -- confetti out of "DING!"
        sounds = { { at = 0, id = 878 } },
        flashes = {},
    },
    fun = {
        duration = 5,
        corner = 45,
        burst = 30,
        sounds = {
            { at = 0, id = 8959 },
            { at = 0.35, id = 878 },
            { at = 0.7, id = 120 },
            { at = 0.95, id = 120 },
        },
        flashes = { 0, 0.5 },
    },
}
local CONFETTI_POOL = 120
local FLASH_PEAK = 0.4
local POP_EVERY = 0.3       -- fun mode: seconds between pop-up words
local POP_UNTIL = 3.2       -- fun mode: no new pop-ups after this

local POP_WORDS = {
    "DING!", "GRATS!", "GZ", "LEVEL UP!!", "+1", "WOOO", "DINGUS!", "YEAH!!",
    "ding ding ding", "BIG DING", "!!!", "gz gz gz",
}

local QUIPS = {
    "Your class trainer would like a word.",
    "Chat, we did it.",
    "The grind provides.",
    "Respect the ding.",
    "XP bar: emptied. Spirit: full.",
    "Another one.",
    "Somewhere, a mob respawns in fear.",
    "Achievement unlocked: number went up.",
    "Brought to you by Fonts\\MORPHEUS.TTF",
}

local random, sin, floor, min, max = math.random, math.sin, math.floor, math.min, math.max

local root, flashFrame, flashTex, ding, level, quip
local pops, confetti = {}, {}
local palette
local style = STYLES.normal
local clock = 0  -- seconds since the celebration started
local nextSound, nextFlash, nextPop = 1, 1, 0
local flashAlpha = 0

-- Hue 0..1 at full saturation and value.
local function Hue(h)
    h = (h % 1) * 6
    local i, f = floor(h), h - floor(h)
    if i == 0 then return 1, f, 0
    elseif i == 1 then return 1 - f, 1, 0
    elseif i == 2 then return 0, 1, f
    elseif i == 3 then return 0, 1 - f, 1
    elseif i == 4 then return f, 0, 1
    end
    return 1, 0, 1 - f
end

-- Each letter its own color, sliding along the rainbow over time.
local function Rainbow(text, offset)
    local out = {}
    for i = 1, #text do
        local r, g, b = Hue(offset + i * 0.09)
        out[i] = ("|cff%02x%02x%02x%s"):format(floor(r * 255), floor(g * 255), floor(b * 255), text:sub(i, i))
    end
    return table.concat(out) .. "|r"
end

-- A font object first, so the string always has a font even if SetFont fails.
local function Text(parent, path, size)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    fs:SetFont(path, size, "THICKOUTLINE")
    return fs
end

-- A 1x1 frame holding one text, so the text can be scaled as a whole.
local function Holder(parent, path, size)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(1, 1)
    holder:EnableMouse(false)
    holder.text = Text(holder, path, size)
    holder.text:SetPoint("CENTER")
    return holder
end

-- Springs a little past full size and settles back ("ease out back").
local function SpringIn(f, overshoot)
    if f >= 1 then return 1 end
    local c3 = overshoot + 1
    return max(0.01, 1 + c3 * (f - 1) ^ 3 + overshoot * (f - 1) ^ 2)
end

-- Gold, white and the player's class color.
local function Palette()
    local colors = { { 1, 0.82, 0 }, { 1, 0.93, 0.55 }, { 1, 1, 1 } }
    local _, class = UnitClass("player")
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then table.insert(colors, { c.r, c.g, c.b }) end
    return colors
end

local function Build()
    root = CreateFrame("Frame", "DingusCelebrationFrame", UIParent)
    root:SetAllPoints(UIParent)
    root:SetFrameStrata("HIGH")
    root:EnableMouse(false)
    root:Hide()

    ding = Holder(root, "Fonts\\MORPHEUS.TTF", 64)
    level = Holder(root, "Fonts\\MORPHEUS.TTF", 40)
    quip = Text(root, "Fonts\\FRIZQT__.TTF", 20)
    quip:SetPoint("CENTER", root, "CENTER", 0, 62)
    quip:SetTextColor(1, 1, 1)

    for i = 1, 6 do
        local holder = Holder(root, FONTS[1], 30)
        holder:Hide()
        pops[i] = holder
    end

    for i = 1, CONFETTI_POOL do
        local tex = root:CreateTexture(nil, "OVERLAY")
        tex:SetTexture(WHITE)
        tex:Hide()
        confetti[i] = { tex = tex, life = 0 }
    end

    -- Fun mode's flash: under every other UI element, over the game world.
    flashFrame = CreateFrame("Frame", nil, UIParent)
    flashFrame:SetAllPoints(UIParent)
    flashFrame:SetFrameStrata("BACKGROUND")
    flashFrame:EnableMouse(false)
    flashFrame:Hide()
    flashTex = flashFrame:CreateTexture(nil, "BACKGROUND")
    flashTex:SetAllPoints()
    flashTex:SetTexture(WHITE)
    flashTex:SetBlendMode("ADD")
    flashTex:SetAlpha(0)
end

-- Fire up to `count` pieces of confetti from (x, y), offsets from screen
-- center, with velocities in the given ranges.
local function Fire(count, x, y, vxMin, vxMax, vyMin, vyMax)
    local fired = 0
    for _, c in ipairs(confetti) do
        if fired >= count then return end
        if c.life <= 0 then
            c.life = 2.2 + random() * 1.4
            c.x, c.y = x, y
            c.vx = vxMin + random() * (vxMax - vxMin)
            c.vy = vyMin + random() * (vyMax - vyMin)
            c.spin, c.angle = (random() * 2 - 1) * 10, random() * 6.28
            c.tex:SetSize(4 + random() * 5, 7 + random() * 7)
            if style == STYLES.fun then
                c.tex:SetVertexColor(Hue(random()))
            else
                c.tex:SetVertexColor(unpack(palette[random(#palette)]))
            end
            c.tex:Show()
            fired = fired + 1
        end
    end
end

local function Pop()
    local holder
    for _, p in ipairs(pops) do
        if not p.life then holder = p; break end
    end
    if not holder then return end
    holder.life, holder.age = 0.9, 0
    holder.x, holder.y = random(-380, 380), random(-120, 260)
    holder.text:SetFont(FONTS[random(#FONTS)], random(36, 54), "THICKOUTLINE")
    holder.text:SetText(POP_WORDS[random(#POP_WORDS)])
    holder.text:SetTextColor(Hue(random()))
    holder:Show()
end

local function Stop()
    root:Hide()
    flashFrame:Hide()
    flashAlpha = 0
    flashTex:SetAlpha(0)
    for _, p in ipairs(pops) do p:Hide(); p.life = nil end
    for _, c in ipairs(confetti) do c.tex:Hide(); c.life = 0 end
end

local function OnUpdate(_, elapsed)
    clock = clock + elapsed
    if clock >= style.duration then
        Stop()
        return
    end
    local fun = style == STYLES.fun

    while style.sounds[nextSound] and clock >= style.sounds[nextSound].at do
        pcall(PlaySound, style.sounds[nextSound].id, "Master")
        nextSound = nextSound + 1
    end

    if style.flashes[nextFlash] and clock >= style.flashes[nextFlash] then
        flashTex:SetVertexColor(Hue(random()))
        flashAlpha = FLASH_PEAK
        nextFlash = nextFlash + 1
    end
    flashAlpha = max(0, flashAlpha - elapsed * 2)
    flashTex:SetAlpha(flashAlpha)

    if fun and clock >= nextPop and clock < POP_UNTIL then
        Pop()
        nextPop = clock + POP_EVERY
    end

    root:SetAlpha(min(1, (style.duration - clock) / FADE))

    -- In fun mode "DING!" also wobbles, pulses and cycles through the
    -- rainbow, calming down as it goes.
    local grow = SpringIn(clock / INTRO, fun and 1.7 or 1.2)
    local x, scale = 0, grow
    if fun then
        x = sin(clock * 23) * 8 * (1 - clock / style.duration) / grow
        scale = grow * (1 + 0.08 * sin(clock * 9))
        ding.text:SetText(Rainbow("DING!", clock * 0.8))
    end
    ding:SetScale(scale)
    ding:ClearAllPoints()
    ding:SetPoint("CENTER", root, "CENTER", x, 170 / scale)

    local grow2 = SpringIn(max(0, clock - 0.12) / INTRO, fun and 1.7 or 1.2)
    level:SetScale(grow2)
    level:ClearAllPoints()
    level:SetPoint("CENTER", root, "CENTER", 0, 112 / grow2)

    for _, p in ipairs(pops) do
        if p.life then
            p.age = p.age + elapsed
            local f = p.age / p.life
            if f >= 1 then
                p.life = nil
                p:Hide()
            else
                local s = 0.5 + 2 * f
                p:SetScale(s)
                p:ClearAllPoints()
                p:SetPoint("CENTER", root, "CENTER", p.x / s, (p.y + 80 * f) / s)
                p:SetAlpha(f < 0.5 and 1 or (1 - f) * 2)
            end
        end
    end

    -- Confetti falls with gravity and air drag, and tumbles.
    local drag = max(0, 1 - 1.2 * elapsed)
    for _, c in ipairs(confetti) do
        if c.life > 0 then
            c.life = c.life - elapsed
            if c.life <= 0 then
                c.tex:Hide()
            else
                c.vx, c.vy = c.vx * drag, c.vy * drag - 700 * elapsed
                c.x, c.y = c.x + c.vx * elapsed, c.y + c.vy * elapsed
                c.angle = c.angle + c.spin * elapsed
                c.tex:SetRotation(c.angle)
                c.tex:ClearAllPoints()
                c.tex:SetPoint("CENTER", root, "CENTER", c.x, c.y)
            end
        end
    end
end

local function Settings()
    return ns.db or {}
end

function Celebration:IsEnabled() return Settings().celebrate ~= false end
function Celebration:IsFun() return Settings().fun == true end
function Celebration:ScreenshotsEnabled() return Settings().screenshot == true end
function Celebration:IsPlaying() return root:IsShown() end

-- Show it for `newLevel`, in the current style. A preview skips the screenshot.
function Celebration:Play(newLevel, preview)
    Stop()
    style = self:IsFun() and STYLES.fun or STYLES.normal
    local fun = style == STYLES.fun
    clock, nextSound, nextFlash, nextPop = 0, 1, 1, 0
    palette = palette or Palette()
    self.shownLevel, self.shownFun = newLevel, fun

    ding.text:SetText("DING!")
    ding.text:SetTextColor(1, 0.82, 0)
    level.text:SetText(("LEVEL %d"):format(newLevel))
    if fun then
        level.text:SetTextColor(1, 0.82, 0)
        quip:SetText(QUIPS[random(#QUIPS)])
        quip:Show()
        flashFrame:Show()
    else
        level.text:SetTextColor(1, 1, 1)
        quip:Hide()
    end
    root:SetAlpha(1)
    root:Show()

    local w, h = root:GetWidth() / 2, root:GetHeight() / 2
    Fire(style.corner, -w + 40, -h + 40, 100, 550, 650, 1100)
    Fire(style.corner, w - 40, -h + 40, -550, -100, 650, 1100)
    Fire(style.burst, 0, 170, -450, 450, 100, 600)
    OnUpdate(root, 0)

    if not preview and self:ScreenshotsEnabled() then
        C_Timer.After(SCREENSHOT_DELAY, Screenshot)
    end
end

Build()
root:SetScript("OnUpdate", OnUpdate)

ns:RegisterEvent("PLAYER_LEVEL_UP", function(_, newLevel)
    if Celebration:IsEnabled() then
        Celebration:Play(newLevel or UnitLevel("player"))
    end
end)
