-- Ding celebration: when you level, a gold "DING!" and "LEVEL N" spring in
-- over the middle of the screen with a burst of confetti and a fanfare, then
-- fade out after a few seconds. Optionally takes a screenshot.
--
-- Festive, not obnoxious (SwingHider's fun mode is the obnoxious one): no
-- screen flash, one sound on top of the game's own level-up sound, and the
-- confetti is gold, white and your class color.
--
-- Everything ignores the mouse and nothing can be moved, so it never eats a
-- click, even mid-fight. The OnUpdate only runs while it's showing.
--
-- /dingus ding previews it. /dingus celebrate on|off and
-- /dingus screenshot on|off are the settings (account-wide).

local _, ns = ...

local Celebration = {}
ns.Celebration = Celebration

local WHITE = "Interface\\Buttons\\WHITE8X8"

local DURATION = 4          -- seconds on screen
local FADE = 1              -- the last second fades out
local INTRO = 0.45          -- the text springs in over this long
local CONFETTI = 30         -- pieces from each corner
local FANFARE = 878         -- sound kit ID: quest complete
local SCREENSHOT_DELAY = 1  -- seconds in, so the text and confetti are on screen

local random, floor, min, max = math.random, math.floor, math.min, math.max

local root, ding, level
local confetti = {}
local palette
local clock = 0  -- seconds since the celebration started

-- A 1x1 frame holding one text, so the text can be scaled as a whole.
local function Holder(parent, size, r, g, b)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(1, 1)
    holder:EnableMouse(false)
    -- A font object first, so the string always has a font even if SetFont fails.
    holder.text = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    holder.text:SetFont("Fonts\\MORPHEUS.TTF", size, "THICKOUTLINE")
    holder.text:SetTextColor(r, g, b)
    holder.text:SetPoint("CENTER")
    return holder
end

-- Springs a little past full size and settles back ("ease out back").
local function SpringIn(f)
    if f >= 1 then return 1 end
    local c1 = 1.2
    local c3 = c1 + 1
    return max(0.01, 1 + c3 * (f - 1) ^ 3 + c1 * (f - 1) ^ 2)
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

    ding = Holder(root, 64, 1, 0.82, 0)
    ding.text:SetText("DING!")
    level = Holder(root, 40, 1, 1, 1)

    for i = 1, CONFETTI * 2 do
        local tex = root:CreateTexture(nil, "OVERLAY")
        tex:SetTexture(WHITE)
        tex:Hide()
        confetti[i] = { tex = tex, life = 0 }
    end
end

-- Fire `count` pieces of confetti from (x, y), offsets from screen center.
local function Fire(first, count, x, y, vxMin, vxMax)
    for i = first, first + count - 1 do
        local c = confetti[i]
        c.life = 2.2 + random() * 1.2
        c.x, c.y = x, y
        c.vx = vxMin + random() * (vxMax - vxMin)
        c.vy = 650 + random() * 400
        c.spin, c.angle = (random() * 2 - 1) * 8, random() * 6.28
        c.tex:SetSize(4 + random() * 4, 7 + random() * 6)
        c.tex:SetVertexColor(unpack(palette[random(#palette)]))
        c.tex:Show()
    end
end

local function Stop()
    root:Hide()
    for _, c in ipairs(confetti) do c.tex:Hide(); c.life = 0 end
end

local function OnUpdate(_, elapsed)
    clock = clock + elapsed
    if clock >= DURATION then
        Stop()
        return
    end

    root:SetAlpha(min(1, (DURATION - clock) / FADE))

    local grow = SpringIn(clock / INTRO)
    ding:SetScale(grow)
    ding:ClearAllPoints()
    ding:SetPoint("CENTER", root, "CENTER", 0, 170 / grow)

    local grow2 = SpringIn(max(0, clock - 0.12) / INTRO)
    level:SetScale(grow2)
    level:ClearAllPoints()
    level:SetPoint("CENTER", root, "CENTER", 0, 112 / grow2)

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
function Celebration:ScreenshotsEnabled() return Settings().screenshot == true end
function Celebration:IsPlaying() return root:IsShown() end

-- Show it for `newLevel`. A preview skips the screenshot.
function Celebration:Play(newLevel, preview)
    Stop()
    clock = 0
    palette = palette or Palette()
    self.shownLevel = newLevel
    level.text:SetText(("LEVEL %d"):format(newLevel))
    root:SetAlpha(1)
    root:Show()

    local w, h = root:GetWidth() / 2, root:GetHeight() / 2
    Fire(1, CONFETTI, -w + 40, -h + 40, 100, 450)
    Fire(CONFETTI + 1, CONFETTI, w - 40, -h + 40, -450, -100)
    OnUpdate(root, 0)

    pcall(PlaySound, FANFARE, "Master")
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
