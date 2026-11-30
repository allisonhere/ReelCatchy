-- The statistics dashboard HUD.
local _, ns = ...
local L = ns.L
local K = ns.Kit
local C = K.C

local Dashboard = {}
ns.Dashboard = Dashboard

local WIDTH, HEIGHT, GRACE = 270, 330, 30
local panel, graceUntil, dismissed

local function Money(copper)
    if GetMoneyString then return GetMoneyString(copper) end
    return string.format("%dg %ds %dc", math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local ROWS = {
    { L["Session time"], function() return K.Duration(ns.Stats:Duration()) end },
    { L["Casts"], function(s) return s.casts end },
    { L["Catches"], function(s) return s.catches end },
    { L["Catch rate"], function(s) return string.format("%d%%", math.floor(ns.Stats.Rate(s) * 100 + 0.5)) end },
    { L["Missed"], function(s) return s.misses end },
    { L["Catches per hour"], function(s)
        return string.format("%.1f", ns.Stats.PerHour(s.catches, ns.Stats:Duration()))
    end },
    { L["Last 20 casts"], function(s)
        local rate, n = ns.Stats.RollingRate(s)
        return n > 0 and string.format("%d%%", math.floor(rate * 100 + 0.5)) or "-"
    end },
    { L["Average bite"], function(s)
        return s.biteCount > 0 and string.format(L["%.1f s"], s.biteSum / s.biteCount) or "-"
    end },
    { L["Time between casts"], function(s)
        return s.gapCount > 0 and string.format(L["%.1f s"], s.gapSum / s.gapCount) or "-"
    end },
    { L["Unlooted casts"], function(s) return s.unlooted end },
    { L["Best streak"], function(s) return s.best end },
    { L["Gold"], function(s) return Money(s.gold) end, "DashboardGold" },
}

local function Create()
    panel = K.FloatingPanel("ReelCatchyDashboard", WIDTH, HEIGHT, "dashboard", { "BOTTOMLEFT", 20, 140 })
    panel:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then
            dismissed = true
            self:Hide()
        end
    end)
    local title = K.Text(panel, 14, K.AC)
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText(L["Fishing dashboard"])
    panel.rows = {}
    for i = 1, #ROWS do
        local label = K.Text(panel, 11, C.muted)
        label:SetPoint("TOPLEFT", 12, -18 - i * 19)
        local value = K.Text(panel, 12, C.text)
        value:SetPoint("TOPRIGHT", -12, -18 - i * 19)
        value:SetJustifyH("RIGHT")
        panel.rows[i] = { label = label, value = value }
    end
    panel.lure = K.Text(panel, 12)
    panel.lure:SetPoint("BOTTOMLEFT", 12, 28)
    panel.detail = K.Text(panel, 10, C.muted)
    panel.detail:SetPoint("BOTTOMLEFT", 12, 12)
    panel.detail:SetWidth(WIDTH - 24)
    local tick = 0
    panel:SetScript("OnUpdate", function(_, delta)
        tick = tick + delta
        if tick >= 0.5 then
            tick = 0
            Dashboard:Update()
        end
    end)
end

function Dashboard:Update()
    local session = ns.Stats:Peek()
    for i, row in ipairs(ROWS) do
        local line = panel.rows[i]
        local shown = not row[3] or ns.Get(row[3])
        line.label:SetShown(shown)
        line.value:SetShown(shown)
        line.label:SetText(row[1])
        line.value:SetText(tostring(row[2](session)))
    end
    local label, detail, kind = ns.LureStatus:Get()
    panel.lure:SetText(label)
    panel.detail:SetText(detail)
    local color = kind == "active" and C.good or (kind == "pending" and C.warn or C.muted)
    panel.lure:SetTextColor(color[1], color[2], color[3])
end

function Dashboard:ShouldShow(now)
    if not ns.Get("Dashboard") or dismissed then return false end
    if graceUntil and now < graceUntil then return true end
    return ns.Tackle.HasPole() and (ns.Mode.on or ns.Get("DashboardAlways"))
end

function Dashboard:Check()
    if not ns.char or not ns.inWorld then return end
    if self:ShouldShow(GetTime()) then
        if not panel then Create() end
        self:Update()
        panel:Show()
    elseif panel then
        panel:Hide()
    end
end

for _, message in ipairs({ "world", "equipment", "fishing:start", "fishing:stop", "stats" }) do
    ns.Listen(message, function() Dashboard:Check() end)
end

local function Toggled(on)
    dismissed = false
    graceUntil = on and GetTime() + GRACE or nil
    Dashboard:Check()
    if on then C_Timer.After(GRACE + 0.1, function() Dashboard:Check() end) end
end

ns.AddCommand("stats", "stats [reset]", L["toggle the dashboard, or reset this session"], function(args)
    if args == "reset" then
        ns.Stats:Reset()
        ns.Print(L["Session statistics reset."])
    elseif args == "" then
        ns.Set("Dashboard", not ns.Get("Dashboard"))
        ns.Print(ns.Get("Dashboard") and L["Dashboard on."] or L["Dashboard off."])
    else
        return false
    end
end)

ns.Option({ key = "Dashboard", default = false, page = "watcher", kind = "toggle",
    label = L["Show the fishing dashboard"], tooltip = L["Right-click the dashboard to dismiss it."],
    onChange = Toggled })
ns.Option({ key = "DashboardAlways", default = false, page = "watcher", kind = "toggle", parent = "Dashboard",
    label = L["Show it whenever a pole is equipped"], onChange = function() Dashboard:Check() end })
ns.Option({ key = "DashboardGold", default = true, page = "watcher", kind = "toggle", parent = "Dashboard",
    label = L["Include gold looted"] })
