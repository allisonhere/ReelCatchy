-- The watcher: a small on-screen list of what this water has given you.
local _, ns = ...
local L, Api, World = ns.L, ns.Api, ns.World
local K = ns.Kit
local C = K.C

local Watcher = {}
ns.Watcher = Watcher

local MAX_LINES, LINE_H, HOVER = 40, 15, 0.5

local providers = {}
-- fn(add) calls add(text, color). Lower priority comes first; place is "first" or "last"
-- to pin a provider to either end of its priority group.
function Watcher:AddProvider(fn, priority, place)
    providers[#providers + 1] = { fn = fn, priority = priority or 50,
        place = place == "first" and -1 or (place == "last" and 1 or 0), order = #providers }
    table.sort(providers, function(a, b)
        if a.priority ~= b.priority then return a.priority < b.priority end
        if a.place ~= b.place then return a.place < b.place end
        return a.order < b.order
    end)
end

function Watcher.Context()
    if IsInRaid and IsInRaid() then return "raid" end
    if IsInGroup and IsInGroup() then return "party" end
    return "solo"
end

-- Saved position and scale for the current group context.
local function Place()
    local places = ns.Branch("char", "watcher")
    local context = Watcher.Context()
    if not places[context] then
        local solo = places.solo
        places[context] = solo and { point = solo.point, scale = solo.scale } or {}
    end
    return places[context], context
end

local panel, timerLine
local shownContext

local function ApplyPlace()
    local place, context = Place()
    shownContext = context
    panel:SetScale(place.scale or 1)
    panel:ClearAllPoints()
    local p = place.point
    if p then
        panel:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else
        panel:SetPoint("LEFT", UIParent, "LEFT", 40, 80)
    end
end

local function Create()
    panel = CreateFrame("Frame", "ReelCatchyWatcher", UIParent)
    panel:SetSize(200, 60)
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    K.Backdrop(panel, 0.75)
    panel.title = K.Text(panel, 12, K.AC)
    panel.title:SetPoint("TOPLEFT", 8, -6)
    panel.title:SetText(L["Fish Watcher"])
    panel.lines = {}
    -- Draggable only after the pointer has rested on it, so stray clicks pass by.
    local over, outside, unlocked = 0, 0, false
    panel:SetScript("OnDragStart", function(self) if unlocked then self:StartMoving() self.moving = true end end)
    panel:SetScript("OnDragStop", function(self)
        if not self.moving then return end
        self.moving = false
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint(1)
        Place().point = { point, relative, x, y }
    end)
    local tick = 0
    panel:SetScript("OnUpdate", function(self, delta)
        if self:IsMouseOver() then
            over, outside = over + delta, 0
            if over >= HOVER and not unlocked then
                unlocked = true
                self.border:SetColor(K.AC[1], K.AC[2], K.AC[3], 0.9)
            end
        else
            over, outside = 0, outside + delta
            if outside >= HOVER and unlocked and not self.moving then
                unlocked = false
                self.border:SetColor(C.line[1], C.line[2], C.line[3], C.line[4])
            end
        end
        tick = tick + delta
        if timerLine and tick >= 0.2 then
            tick = 0
            timerLine:SetText(Watcher.TimeText())
        end
    end)
    ApplyPlace()
end

function Watcher.TimeText()
    local visit, total = ns.Mode:Elapsed()
    return string.format(L["Time %s / %s"], K.Duration(visit), K.Duration(total))
end

-- Fish lines for a subzone: lifetime and session figures, pool catches removed.
function Watcher.FishRows(mapId, subKey)
    local Catches = ns.Catches
    local map = Catches:Map(mapId)
    local sub = map and map.subs[subKey]
    local session = Catches:SessionCounts(mapId, subKey)
    local pooled = ns.Pools:SubzoneCounts(mapId, subKey)
    local rows, total, sessionTotal, coins, missed = {}, 0, 0, {}, 0
    local onlySession = ns.Get("WatchSessionOnly")
    for id, stored in pairs(sub and sub.items or {}) do
        local count = math.max(0, stored - (pooled[id] or 0))
        local now = session[id] or 0
        local item = Catches:Item(id)
        local coin = item and Catches.COIN_ICONS[item.icon]
        if count > 0 and (not onlySession or now > 0) and not Catches:IsHidden(id) then
            local shown = onlySession and now or count
            if coin then
                coins[coin] = (coins[coin] or 0) + shown
            elseif Catches.MISSED[id] then
                missed = missed + shown
            elseif not (ns.Get("WatchHideGrey") and item and item.quality == 0) then
                local counted = Catches:IsCounted(id)
                if counted then total, sessionTotal = total + shown, sessionTotal + now end
                rows[#rows + 1] = { id = id, name = Catches.ShortName(Catches:Name(id)), count = shown,
                    session = now, counted = counted, color = item and item.color }
            end
        end
    end
    Catches.Sort(rows, ns.Get("SortByCount"))
    return rows, total, sessionTotal, coins, missed
end

function Watcher:Lines()
    local lines = {}
    local function Add(text, color, kind) lines[#lines + 1] = { text = text, color = color, kind = kind } end
    local mapId = World.MapId() or 0
    local subKey, subName = World.Subzone(mapId)
    ns.Catches:Adopt(mapId, subKey, subName)

    if ns.Get("WatchTime") then Add(Watcher.TimeText(), C.muted, "time") end
    local rank, bonus = ns.Skill:Current()
    if ns.Get("WatchZoneSkill") then
        local need = ns.Skill:Required(mapId)
        if need then
            local chance = ns.Skill:CatchChance(rank + bonus, need)
            Add(string.format(L["Zone skill %d  (%d%% catch)"], need, math.floor(chance * 100)),
                chance >= 1 and C.good or C.warn)
        else
            Add(L["Zone skill unknown"], C.muted)
        end
    end
    for _, provider in ipairs(providers) do
        ns.Safe(provider.fn, function(text, color) Add(text, color) end)
    end

    local rows, total, sessionTotal, coins, missed = Watcher.FishRows(mapId, subKey)
    if ns.Get("WatchSkill") and rank > 0 then
        local since, per = ns.Skill:Progress()
        Add(string.format(L["Skill %d +%d  (about %d to next)"], rank, bonus, math.max(1, per - since)), C.gold)
    end
    local totals = tostring(total)
    if sessionTotal > 0 and not ns.Get("WatchSessionOnly") then totals = totals .. " (+" .. sessionTotal .. ")" end
    Add(string.format(L["Total catches: %s"], totals), C.text)

    local percent = ns.Get("WatchPercent")
    for _, row in ipairs(rows) do
        local text = row.name .. "  " .. row.count
        if row.session > 0 and not ns.Get("WatchSessionOnly") then text = text .. " (+" .. row.session .. ")" end
        if percent and row.counted and total > 0 then
            text = text .. string.format("  %d%%", math.floor(row.count * 100 / total + 0.5))
        end
        Add(text, row.color or C.text)
    end
    local money = {}
    for _, kind in ipairs({ { "gold", L["gold"] }, { "silver", L["silver"] }, { "copper", L["copper"] } }) do
        if coins[kind[1]] then money[#money + 1] = coins[kind[1]] .. " " .. kind[2] end
    end
    if #money > 0 then Add(string.format(L["Coins: %s"], table.concat(money, ", ")), C.gold) end
    if missed > 0 then Add(string.format(L["Missed: %d"], missed), C.bad) end
    return lines
end

function Watcher:ShouldShow()
    return ns.Get("Watcher") and (not ns.Get("WatchOnlyFishing") or ns.Mode.on)
end

function Watcher:Refresh()
    if not ns.char or not ns.inWorld then return end
    if not self:ShouldShow() then
        if panel then panel:Hide() end
        return
    end
    if not panel then Create() end
    if shownContext ~= Watcher.Context() then ApplyPlace() end
    local lines = self:Lines()
    local widest = panel.title:GetStringWidth()
    timerLine = nil
    local count = math.min(MAX_LINES, #lines)
    for i = 1, math.max(count, #panel.lines) do
        local text = panel.lines[i]
        local line = i <= count and lines[i]
        if line and not text then
            text = K.Text(panel, 11)
            text:SetPoint("TOPLEFT", 8, -8 - i * LINE_H)
            panel.lines[i] = text
        end
        if line then
            text:SetText(line.text)
            local c = line.color or C.text
            text:SetTextColor(c[1], c[2], c[3])
            text:Show()
            widest = math.max(widest, text:GetStringWidth())
            if line.kind == "time" then timerLine = text end
        elseif text then
            text:Hide()
        end
    end
    panel:SetSize(math.max(150, widest + 20), 16 + (count + 1) * LINE_H)
    panel:Show()
end

function Watcher:Recentre()
    local place = Place()
    place.point = { "CENTER", "CENTER", 0, 0 }
    if panel then ApplyPlace() end
end

local queued = false
local function Soon()
    if queued then return end
    queued = true
    C_Timer.After(0.1, function()
        queued = false
        Watcher:Refresh()
    end)
end

for _, message in ipairs({ "catch", "catches:changed", "option", "skill", "inventory", "world",
    "fishing:start", "fishing:stop", "loot:closed", "pools:changed" }) do
    ns.Listen(message, Soon)
end
for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA",
    "GROUP_ROSTER_UPDATE", "QUEST_LOG_UPDATE" }) do
    ns.On(event, Soon)
end

ns.AddCommand("watcher", "watcher reset", L["recentre the fish watcher"], function(args)
    if args ~= "reset" then return false end
    Watcher:Recentre()
end)

local function Option(key, default, label, extra)
    local def = { key = key, default = default, page = "watcher", kind = "toggle", label = label,
        parent = "Watcher" }
    for k, v in pairs(extra or {}) do def[k] = v end
    ns.Option(def)
end
ns.Option({ key = "Watcher", default = true, page = "watcher", kind = "toggle", label = L["Show the fish watcher"] })
Option("WatchSkill", true, L["Show your skill and catches to the next point"])
Option("WatchOnlyFishing", true, L["Only while fishing"])
Option("WatchZoneSkill", false, L["Show the zone's skill requirement"])
Option("WatchPercent", true, L["Show percentages"])
Option("WatchTime", false, L["Show time spent fishing"])
Option("WatchSessionOnly", false, L["Only this session's catches"])
Option("WatchHideGrey", false, L["Hide grey items"])
ns.Option({ key = "WatcherScale", default = 100, min = 60, max = 160, step = 10, page = "watcher",
    kind = "slider", parent = "Watcher", label = L["Size (saved per solo, party and raid)"],
    format = function(v) return v .. "%" end,
    onChange = function(v)
        Place().scale = v / 100
        if panel then ApplyPlace() end
    end })
