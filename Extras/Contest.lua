-- The Stranglethorn fishing contest: schedule, countdown panel and pool-only casting.
local _, ns = ...
local L, Api = ns.L, ns.Api

local Contest = {}
ns.Contest = Contest

local START_HOUR, LENGTH, LEAD, GOAL, FISH = 14, 2 * 3600, 2 * 3600, 40, 19807
local MAPS = { [224] = true, [210] = true, [50] = true, [1434] = true }
local ART = "Calendar_FishingExtravaganza"

local today, startHour, startMinute = false, START_HOUR, 0
local won

function Contest.InZone() return MAPS[ns.World.MapId() or 0] == true end

local function CheckCalendar()
    local C = C_Calendar
    if not (C and C.GetNumDayEvents and C_DateAndTime) then return end
    local now = C_DateAndTime.GetCurrentCalendarTime()
    today = false
    for i = 1, C.GetNumDayEvents(0, now.monthDay) do
        local event = C.GetDayEvent(0, now.monthDay, i)
        local texture = event and event.iconTexture
        local accepted = event and event.title and string.find(event.title, L["Fishing Extravaganza"], 1, true)
        if accepted or (type(texture) == "string" and string.find(texture, ART, 1, true)) then
            today = true
            if event.startTime and event.startTime.hour then
                startHour, startMinute = event.startTime.hour, event.startTime.minute or 0
            end
        end
    end
end

local function ServerSeconds()
    if C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime then
        local t = C_DateAndTime.GetCurrentCalendarTime()
        return t.hour * 3600 + t.minute * 60 + (time() % 60)
    end
    local hour, minute = GetGameTime()
    return hour * 3600 + minute * 60 + (time() % 60)
end

-- "before"|"running", seconds; nil outside the window.
function Contest.Phase(now, start)
    if now >= start - LEAD and now < start then return "before", start - now end
    if now >= start and now < start + LENGTH then return "running", start + LENGTH - now end
end

function Contest:Active()
    if not (ns.Get("Contest") and today) then return end
    return Contest.Phase(ServerSeconds(), startHour * 3600 + startMinute * 60)
end

local panel
local function Panel()
    if panel then return panel end
    local K = ns.Kit
    panel = K.FloatingPanel("ReelCatchyContest", 230, 62, "contestPoint", { "TOP", 0, -160 })
    panel.title = K.Text(panel, 12, K.AC)
    panel.title:SetPoint("TOPLEFT", 10, -8)
    panel.title:SetText(L["Fishing Extravaganza"])
    panel.line = K.Text(panel, 14, K.C.text)
    panel.line:SetPoint("TOPLEFT", 10, -26)
    panel.note = K.Text(panel, 11, K.C.muted)
    panel.note:SetPoint("TOPLEFT", 10, -44)
    return panel
end

local function Clock(seconds)
    return string.format("%d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
end

function Contest:Update()
    local phase, left = self:Active()
    if not phase then
        if panel then panel:Hide() end
        if phase == nil then won = nil end
        return
    end
    local p = Panel()
    p:Show()
    if phase == "before" then
        p.line:SetText(string.format(L["Starts in %s"], Clock(left)))
        if left < 600 then p.line:SetTextColor(1, 0.35, 0.3) else p.line:SetTextColor(0.96, 0.94, 0.86) end
        p.note:SetText("")
    else
        local count = Api.ItemCount(FISH)
        local t = math.min(1, count / GOAL)
        p.line:SetText(string.format(L["%s left   %d / %d"], Clock(left), count, GOAL))
        p.line:SetTextColor(1 - 0.7 * t, 0.45 + 0.45 * t, 0.3)
        p.note:SetText(won and L["A winner has been announced."] or "")
    end
end

local driver = CreateFrame("Frame")
local elapsed = 1
driver:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 1 then return end
    elapsed = 0
    if ns.char and ns.Get("Contest") then Contest:Update() elseif panel then panel:Hide() end
end)

ns.On("CHAT_MSG_MONSTER_YELL", function(message)
    if Contest:Active() == "running" and Api.Readable(message)
        and string.find(message, L["won the Fishing"], 1, true) then
        won = true
    end
end)

ns.Listen("world", function()
    if C_Calendar and C_Calendar.OpenCalendar then C_Calendar.OpenCalendar() end
    C_Timer.After(5, CheckCalendar)
end)
ns.On("CALENDAR_UPDATE_EVENT_LIST", CheckCalendar)

ns.EasyCast:AddGate(function(action)
    if not (action.cast and ns.Get("ContestPoolsOnly") and Contest:Active() == "running"
        and Contest.InZone()) then return end
    local title = ns.Channel.TooltipTitle()
    if not ns.Pools:IsPoolName(title) then
        ns.Alert(L["Contest: point at a fishing pool to cast."])
        return "veto"
    end
end)

ns.Option({ key = "Contest", default = false, page = "fun", kind = "toggle",
    label = L["Fishing contest helper"] })
ns.Option({ key = "ContestPoolsOnly", default = false, page = "fun", kind = "toggle", parent = "Contest",
    label = L["During the contest, cast only at pools"] })
