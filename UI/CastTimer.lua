-- A countdown beside the pointer while the fishing line is out.
local _, ns = ...
local L = ns.L
local K = ns.Kit

local CastTimer = {}
ns.CastTimer = CastTimer

local SEGMENTS = 12

local function Pixel(region, width, height)
    if PixelUtil and PixelUtil.SetSize then PixelUtil.SetSize(region, width, height)
    else region:SetSize(width, height) end
end

local function Art(parent, file, right, top, bottom)
    local texture = parent:CreateTexture(nil, "BACKGROUND")
    texture:SetTexture(ns.media .. file)
    texture:SetTexCoord(0, right or 1, top or 0, bottom or 1)
    texture:SetAllPoints()
    return texture
end

local builders = {}

function builders.watch(f)
    Pixel(f, 48, 48)
    Art(f, "CastTimerClockFace")
    local swipe = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    swipe:SetAllPoints()
    swipe:SetSwipeTexture(ns.media .. "CastTimerClockProgress")
    swipe:SetSwipeColor(1, 1, 1, 1)
    swipe:SetDrawEdge(false)
    swipe:SetDrawBling(false)
    swipe:SetHideCountdownNumbers(true)
    local over = CreateFrame("Frame", nil, f)
    over:SetAllPoints()
    over:SetFrameLevel(swipe:GetFrameLevel() + 2)
    local text = K.Text(over, 15, K.C.text, "OUTLINE")
    text:SetPoint("CENTER")
    return function(fraction, seconds, duration)
        duration = duration or (fraction > 0 and seconds / fraction or 0)
        local ends = GetTime() + seconds
        if not swipe.ends or math.abs(swipe.ends - ends) > 0.5 then
            swipe.ends = ends
            swipe:SetCooldown(ends - duration, duration)
        end
        text:SetText(tostring(math.ceil(seconds)))
    end
end

function builders.segments(f)
    Pixel(f, 228, 36)
    Art(f, "CastTimerBarFace", 228 / 256, 0, 36 / 64)
    local label = K.Text(f, 11, K.C.text)
    label:SetPoint("LEFT", 14, 1)
    label:SetText(L["FISHING"])
    local segments = {}
    for i = 1, SEGMENTS do
        local segment = K.Tex(f, "ARTWORK")
        Pixel(segment, 6, 12)
        segment:SetPoint("LEFT", 74 + (i - 1) * 8, 1)
        segments[i] = segment
    end
    local marker = K.Tex(f, "ARTWORK", { 1, 0.55, 0.2 })
    Pixel(marker, 3, 18)
    marker:SetPoint("LEFT", 175, 1)
    local text = K.Text(f, 13, K.C.text)
    text:SetPoint("RIGHT", -16, 1)
    return function(fraction, seconds)
        local lit = math.ceil(fraction * SEGMENTS)
        for i, segment in ipairs(segments) do
            if i <= lit then segment:SetVertexColor(0.35, 0.9, 0.95, 1)
            else segment:SetVertexColor(0.03, 0.1, 0.12, 1) end
        end
        text:SetText(string.format("%.1f", seconds))
    end
end

function builders.mono(f)
    local scale = 0.45
    Pixel(f, 228 * scale, 36 * scale)
    Art(f, "CastTimerBarFace", 228 / 256, 0, 36 / 64):SetDesaturated(true)
    local x, full, height = 10 * scale, 208 * scale, 12 * scale
    local function Cap()
        local cap = f:CreateTexture(nil, "ARTWORK")
        cap:SetTexture(ns.media .. "CastTimerSolidCap")
        cap:SetTexCoord(0, 12 / 16, 0, 12 / 16)
        cap:SetSize(height, height)
        cap:SetVertexColor(0.86, 0.88, 0.88)
        return cap
    end
    local left, right = Cap(), Cap()
    local middle = K.Tex(f, "ARTWORK", { 0.86, 0.88, 0.88 })
    middle:SetHeight(height)
    left:SetPoint("LEFT", x, 1)
    middle:SetPoint("LEFT", x + height / 2, 1)
    return function(fraction)
        local width = math.max(height, full * fraction)
        middle:SetWidth(math.max(0.1, width - height))
        right:ClearAllPoints()
        right:SetPoint("LEFT", x + width - height, 1)
        for _, part in ipairs({ left, middle, right }) do part:SetShown(fraction > 0) end
    end
end

function builders.number(f)
    Pixel(f, 92, 38)
    Art(f, "CastTimerNumberFace", 1, 6 / 64, 59 / 64)
    local text = K.Text(f, 17, K.C.text)
    text:SetPoint("CENTER", 5, 0)
    return function(_, seconds) text:SetText(string.format("%.1f", seconds)) end
end

-- A display of one style; :Set(fractionRemaining, secondsRemaining, duration).
function CastTimer.NewDisplay(parent, style)
    local display = CreateFrame("Frame", nil, parent)
    local update = (builders[style] or builders.number)(display)
    function display:Set(...) update(...) end
    return display
end

local ANCHORS = { above = { "BOTTOM", 0, 26 }, below = { "TOP", 0, -26 }, left = { "RIGHT", -26, 0 },
    right = { "LEFT", 26, 0 } }

local displays, active, driver = {}, nil, nil

-- On-screen scale per style; the segmented bar matches its Settings preview card.
local LIVE_SCALE = { segments = 0.5 }

local function Update()
    if not active or not ns.Channel.endsAt then return end
    local now = GetTime()
    local duration = ns.Channel.endsAt - ns.Channel.startedAt
    local seconds = math.max(0, ns.Channel.endsAt - now)
    active:Set(duration > 0 and seconds / duration or 0, seconds, duration)
    local scale = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    local anchor = ANCHORS[ns.Get("TimerPosition")] or ANCHORS.below
    local own = active:GetScale()
    active:ClearAllPoints()
    active:SetPoint(anchor[1], UIParent, "BOTTOMLEFT", (x / scale + anchor[2]) / own,
        (y / scale + anchor[3]) / own)
end

function CastTimer:Hide()
    if driver then driver:Hide() end
    if active then active:Hide() end
    active = nil
end

function CastTimer:Show()
    self:Hide()
    if not (ns.Get("Timer") and ns.Channel.active and ns.Channel.endsAt) then return end
    local style = ns.Get("TimerStyle")
    if not displays[style] then
        displays[style] = CastTimer.NewDisplay(UIParent, style)
        displays[style]:SetFrameStrata("TOOLTIP")
    end
    active = displays[style]
    active:SetScale(LIVE_SCALE[style] or 1)
    active:SetAlpha(ns.Get("TimerOpacity") / 100)
    if not driver then
        driver = CreateFrame("Frame")
        driver:SetScript("OnUpdate", Update)
    end
    Update()
    active:Show()
    driver:Show()
end

ns.Listen("cast:start", function() CastTimer:Show() end)
ns.Listen("cast:stop", function() CastTimer:Hide() end)

local function Redraw() CastTimer:Show() end
ns.Option({ key = "Timer", default = true, page = "timers", kind = "toggle", label = L["Show the cast timer"],
    onChange = Redraw })
ns.Option({ key = "TimerStyle", default = "watch", page = "timers", onChange = Redraw })
ns.Option({ key = "TimerPosition", default = "below", page = "timers", kind = "choice", parent = "Timer",
    label = L["Position by the pointer"], onChange = Redraw, choices = { { "above", L["Above"] },
        { "below", L["Below"] }, { "left", L["Left"] }, { "right", L["Right"] } } })
ns.Option({ key = "TimerOpacity", default = 100, min = 20, max = 100, step = 5, page = "timers",
    kind = "slider", parent = "Timer", label = L["Opacity"], format = function(v) return v .. "%" end,
    onChange = Redraw })
