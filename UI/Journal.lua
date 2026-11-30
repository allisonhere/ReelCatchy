-- The journal page: session summary, highlights, history, catch map and rankings.
local _, ns = ...
local L, World = ns.L, ns.World
local K = ns.Kit
local C, AC = K.C, K.AC

local Journal = {}
ns.Journal = Journal

local WIDTH = K.COL_W * 2 + K.COL_GAP
local DAYS = 14

---------------------------------------------------------------- data
-- The last 14 days, oldest first: { date, day, casts, catches }.
function Journal.Days(now)
    local stored = ns.Branch("char", "stats").days or {}
    local list = {}
    for back = DAYS - 1, 0, -1 do
        local stamp = (now or time()) - back * 86400
        local key = date("%Y-%m-%d", stamp)
        local bucket = stored[key]
        list[#list + 1] = { date = key, day = date("%d", stamp),
            casts = bucket and bucket.casts or 0, catches = bucket and bucket.catches or 0 }
    end
    return list
end

-- Top catches { name, count } and top waters { name, count } from the database.
function Journal.Rankings(limit)
    local fish, waters = {}, {}
    for id, entry in pairs(ns.Catches:ByItem()) do
        if ns.Catches:IsCounted(id) then
            fish[#fish + 1] = { name = ns.Catches:Name(id), count = entry.total }
        end
    end
    for _, zone in ipairs(ns.Catches:Zones()) do
        for key, sub in pairs(zone.subs) do
            waters[#waters + 1] = { name = World.SubzoneName(key, sub.names), count = sub.total or 0 }
        end
    end
    local function Top(list)
        ns.Catches.Sort(list, true)
        for i = #list, limit + 1, -1 do list[i] = nil end
        return list
    end
    return Top(fish), Top(waters)
end

local function Percent(value) return string.format("%d%%", math.floor(value * 100 + 0.5)) end

---------------------------------------------------------------- widgets
local function Card(parent, height, title)
    local card = CreateFrame("Frame", nil, parent)
    card:SetSize(WIDTH, height)
    K.Tex(card, "BACKGROUND", C.panel):SetAllPoints()
    K.Border(card)
    if title then
        local head = K.Text(card, 13, AC)
        head:SetPoint("TOPLEFT", 12, -10)
        head:SetText(title)
    end
    return card
end

local function Figure(card, x, y, size, caption, width)
    local value = K.Text(card, size, C.text)
    value:SetPoint("TOPLEFT", x, y)
    value:SetWidth(width)
    value:SetWordWrap(false)
    local label = K.Text(card, 10, C.muted)
    label:SetPoint("TOPLEFT", x, y - size - 6)
    label:SetText(caption)
    return value
end

local function Summary(page)
    local card = Card(page.canvas, 120, L["Summary"])
    local third, quarter = (WIDTH - 24) / 3, (WIDTH - 24) / 4
    local big = {
        Figure(card, 12, -32, 24, L["Session catches"], third),
        Figure(card, 12 + third, -32, 24, L["Catch rate"], third),
        Figure(card, 12 + 2 * third, -32, 24, L["Session time"], third),
    }
    local small = {}
    for i, caption in ipairs({ L["Recorded catches"], L["Items recorded"], L["Per hour"], L["Best streak"] }) do
        small[i] = Figure(card, 12 + (i - 1) * quarter, -82, 14, caption, quarter)
    end
    function card:Refresh()
        local s, life = ns.Stats:Peek(), ns.Stats:Lifetime()
        local recorded, distinct = ns.Catches:Totals()
        big[1]:SetText(s.catches)
        big[2]:SetText(Percent(ns.Stats.Rate(s)))
        big[3]:SetText(K.Duration(ns.Stats:Duration()))
        small[1]:SetText(recorded)
        small[2]:SetText(distinct)
        small[3]:SetText(string.format("%.1f", ns.Stats.PerHour(s.catches, ns.Stats:Duration())))
        small[4]:SetText(life.best or 0)
    end
    page:Add(card, 120, true)
end

local function Highlights(page)
    local card = Card(page.canvas, 82, L["Highlights"])
    local quarter = (WIDTH - 24) / 4
    local values = {}
    for i, caption in ipairs({ L["Top catch"], L["Favourite water"], L["Today"], L["Recent form"] }) do
        values[i] = Figure(card, 12 + (i - 1) * quarter, -34, 13, caption, quarter - 8)
    end
    function card:Refresh()
        local fish, waters = Journal.Rankings(1)
        local today = Journal.Days()[DAYS]
        local rate, n = ns.Stats.RollingRate(ns.Stats:Peek())
        values[1]:SetText(fish[1] and fish[1].name or "-")
        values[2]:SetText(waters[1] and waters[1].name or "-")
        values[3]:SetText(string.format(L["%d / %d casts"], today.catches, today.casts))
        values[4]:SetText(n > 0 and Percent(rate) or "-")
    end
    page:Add(card, 82, true)
end

local function Chart(page)
    local HEIGHT, PLOT = 210, 130
    local card = Card(page.canvas, HEIGHT, L["Last 14 days"])
    local headline = K.Text(card, 11, C.muted)
    headline:SetPoint("TOPRIGHT", -12, -12)
    local left, base, width = 40, 28, WIDTH - 56
    local grid = {}
    for i = 1, 5 do
        local line = K.Tex(card, "BORDER", { 0.5, 0.7, 0.65, 0.14 })
        line:SetSize(width, 1)
        line:SetPoint("BOTTOMLEFT", left, base + (i - 1) * PLOT / 4)
        local label = K.Text(card, 9, C.muted)
        label:SetPoint("RIGHT", line, "LEFT", -6, 0)
        label:SetJustifyH("RIGHT")
        grid[i] = label
    end
    local slot = width / DAYS
    local bars = {}
    for i = 1, DAYS do
        local hit = CreateFrame("Frame", nil, card)
        hit:SetSize(slot, PLOT + 18)
        hit:SetPoint("BOTTOMLEFT", left + (i - 1) * slot, base - 18)
        hit:EnableMouse(true)
        local casts = K.Tex(card, "ARTWORK", { 0.6, 0.75, 0.72, 0.18 }, 1)
        casts:SetWidth(slot - 10)
        casts:SetPoint("BOTTOM", hit, "BOTTOM", 0, 18)
        local catches = K.Tex(card, "ARTWORK", AC, 2)
        catches:SetWidth(slot - 18)
        catches:SetPoint("BOTTOM", hit, "BOTTOM", 0, 18)
        local number = K.Text(card, 9, C.muted)
        number:SetPoint("BOTTOM", hit, "BOTTOM", 0, 3)
        hit:SetScript("OnEnter", function(self)
            local d = self.data
            if d then
                K.Tooltip(self, d.date, string.format(L["Catches: %d"], d.catches),
                    string.format(L["Casts: %d"], d.casts))
            end
        end)
        hit:SetScript("OnLeave", K.HideTooltip)
        bars[i] = { hit = hit, casts = casts, catches = catches, number = number }
    end
    function card:Refresh()
        local days = Journal.Days()
        local peak, total, casts, active, best = 4, 0, 0, 0, 0
        for _, d in ipairs(days) do
            peak = math.max(peak, d.casts, d.catches)
            total, casts, best = total + d.catches, casts + d.casts, math.max(best, d.catches)
            if d.casts > 0 then active = active + 1 end
        end
        peak = math.ceil(peak / 4) * 4
        for i, label in ipairs(grid) do label:SetText(peak * (i - 1) / 4) end
        for i, d in ipairs(days) do
            local bar = bars[i]
            bar.hit.data = d
            bar.casts:SetShown(d.casts > 0)
            bar.casts:SetHeight(math.max(1, PLOT * d.casts / peak))
            bar.catches:SetShown(d.catches > 0)
            bar.catches:SetHeight(math.max(1, PLOT * d.catches / peak))
            bar.number:SetText(d.day)
            local c = i == DAYS and C.gold or C.muted
            bar.number:SetTextColor(c[1], c[2], c[3])
            if i == DAYS then bar.catches:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 1) end
        end
        headline:SetText(string.format(L["Total %d  •  per fishing day %.1f  •  best %d  •  rate %s"], total,
            active > 0 and total / active or 0, best, Percent(casts > 0 and total / casts or 0)))
    end
    page:Add(card, HEIGHT, true)
end

local function Form(page)
    local card = Card(page.canvas, 62, L["Recent form"])
    local marks = {}
    for i = 1, 20 do
        local mark = K.Tex(card, "ARTWORK")
        mark:SetSize(20, 14)
        mark:SetPoint("BOTTOMLEFT", 12 + (i - 1) * 28, 12)
        marks[i] = mark
    end
    function card:Refresh()
        local outcomes = ns.Stats:Peek().outcomes or {}
        for i, mark in ipairs(marks) do
            local value = outcomes[i]
            local c = value == nil and { 0.4, 0.5, 0.48, 0.2 } or (value and C.good or C.bad)
            mark:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
        end
    end
    page:Add(card, 62, true)
end

local function Map(page)
    local View = ns.CatchMapView
    local MAP_H, ZONES = 390, 8
    local card = Card(page.canvas, MAP_H + 52 + ZONES * 24, L["Catch map"])
    local showcase = View:BuildShowcase(K, WIDTH - 20, MAP_H)
    showcase:SetParent(card)
    showcase:SetPoint("TOPLEFT", 10, -40)
    local filter = K.FlatButton(card, "", 220, 24, function(self)
        local items = { { value = 0, label = L["All fish"] } }
        for _, fish in ipairs(View:FishChoices()) do
            items[#items + 1] = { value = fish.id, label = string.format("%s  (%d)", fish.name, fish.count) }
        end
        K.OpenMenu(self, items, View.filter.fish or 0, function(value)
            View.filter.fish = value ~= 0 and value or nil
            card:Refresh()
        end)
    end)
    filter:SetPoint("TOPRIGHT", -10, -8)
    local rows = {}
    for i = 1, ZONES do
        local row = CreateFrame("Frame", nil, card)
        row:SetSize(WIDTH - 20, 22)
        row:SetPoint("TOPLEFT", 10, -(MAP_H + 46 + (i - 1) * 24))
        row.bar = K.Accent(K.Tex(row, "BACKGROUND"), 0.16)
        row.bar:SetPoint("TOPLEFT")
        row.bar:SetHeight(22)
        row.name = K.Text(row, 12)
        row.name:SetPoint("LEFT", 8, 0)
        row.info = K.Text(row, 11, C.muted)
        row.info:SetPoint("RIGHT", -66, 0)
        row.info:SetJustifyH("RIGHT")
        local show = K.FlatButton(row, L["Show"], 56, 20, function() View:Open(row.mapId, View.filter.fish or 0) end)
        show:SetPoint("RIGHT")
        rows[i] = row
    end
    function card:Refresh()
        showcase:Refresh()
        filter.text:SetText(View.filter.fish and View.FishName(View.filter.fish) or L["All fish"])
        local zones = View:Zones()
        for i, row in ipairs(rows) do
            local zone = zones[i]
            row:SetShown(zone ~= nil)
            if zone then
                row.mapId = zone.mapId
                row.name:SetText(zone.name)
                row.info:SetText(string.format(L["%d catches  •  %d spots"], zone.total, zone.spots))
                row.bar:SetWidth(math.max(2, (WIDTH - 20) * zone.total / zones[1].total))
            end
        end
    end
    page:Add(card, MAP_H + 52 + ZONES * 24, true)
end

local function Rankings(page)
    local function List(title)
        local card = Card(page.canvas, 172, title)
        card:SetWidth(K.COL_W)
        local lines = {}
        for i = 1, 6 do
            local name = K.Text(card, 12)
            name:SetPoint("TOPLEFT", 12, -14 - i * 22)
            name:SetWidth(K.COL_W - 80)
            name:SetWordWrap(false)
            local count = K.Text(card, 12, C.gold)
            count:SetPoint("TOPRIGHT", -12, -14 - i * 22)
            count:SetJustifyH("RIGHT")
            lines[i] = { name, count }
        end
        function card:Fill(list)
            for i, line in ipairs(lines) do
                local entry = list[i]
                line[1]:SetText(entry and (i .. ". " .. entry.name) or "")
                line[2]:SetText(entry and K.Compact(entry.count) or "")
            end
        end
        return card
    end
    local catches, waters = List(L["Top catches"]), List(L["Top waters"])
    function catches:Refresh() self:Fill((Journal.Rankings(6))) end
    function waters:Refresh() self:Fill((select(2, Journal.Rankings(6)))) end
    page:Break()
    page:Add(catches, 172)
    page:Add(waters, 172)
end

local function Performance(page)
    local card = Card(page.canvas, 82, L["Performance"])
    local fifth = (WIDTH - 24) / 5
    local values = {}
    for i, caption in ipairs({ L["Last 20 casts"], L["Average bite"], L["Unlooted"], L["Interrupted"], L["Today"] }) do
        values[i] = Figure(card, 12 + (i - 1) * fifth, -34, 14, caption, fifth - 6)
    end
    function card:Refresh()
        local s = ns.Stats:Peek()
        local rate, n = ns.Stats.RollingRate(s)
        local today = Journal.Days()[DAYS]
        values[1]:SetText(n > 0 and Percent(rate) or "-")
        values[2]:SetText(s.biteCount > 0 and string.format(L["%.1f s"], s.biteSum / s.biteCount) or "-")
        values[3]:SetText(s.unlooted)
        values[4]:SetText(s.interrupted)
        values[5]:SetText(today.catches)
    end
    page:Add(card, 82, true)
end

ns.Window:SetPage({ key = "journal", section = "fishing", label = L["Journal"], order = 3, heavy = true,
    build = function(page)
        Summary(page)
        Highlights(page)
        Chart(page)
        Form(page)
        Map(page)
        Rankings(page)
        Performance(page)
        local function Changed()
            if ns.Window:Current() == "journal" and ns.Window:IsShown() then page:Refresh() end
        end
        ns.Listen("stats", Changed)
        ns.Listen("catches:changed", Changed)
    end })

ns.AddCommand("journal", "journal", L["open the fishing journal"], function() ns.Window:Show("journal") end)
