-- The settings pages and the About page.
local _, ns = ...
local L = ns.L
local K = ns.Kit
local C, AC = K.C, K.AC

local FULL = K.COL_W * 2 + K.COL_GAP
local Window = ns.Window

local function Settings(key, label, order, build)
    Window:SetPage({ key = key, section = "settings", label = label, order = order,
        build = build })
end

-- A dropdown for the gear switcher, or its name when there is only one choice.
local function SwitcherRow(page)
    local row = CreateFrame("Frame", nil, page.canvas)
    row:SetSize(K.COL_W, 48)
    local label = K.Text(row, 12)
    label:SetPoint("TOPLEFT", 0, -2)
    label:SetText(L["Gear switcher"])
    local button = K.FlatButton(row, "", K.COL_W, 24, function(self)
        local items = {}
        for _, def in ipairs(ns.Switcher:List()) do items[#items + 1] = { value = def.key, label = def.name } end
        if #items < 2 then return end
        K.OpenMenu(self, items, ns.Switcher:Current().key, function(value)
            ns.Switcher:Choose(value)
            Window:Refresh()
        end)
    end)
    button:SetPoint("BOTTOMLEFT", 0, 4)
    function row:Refresh()
        button:SetEnabled(#ns.Switcher:List() > 1)
        button.text:SetText(ns.Switcher:Current().name)
    end
    page:Add(row, 48)
end

Settings("general", L["General"], 1, function(page)
    page:Section(L["General"], L["When fishing starts and stops, catch records and map pins."])
    page:Options("general")
    SwitcherRow(page)
end)

Settings("casting", L["Casting"], 2, function(page)
    page:Section(L["Casting"], L["Double-click casting, lures, loot and sound."])
    page:Options("casting")
end)

---------------------------------------------------------------- cast timers
local STYLES = { { "watch", L["Watch"] }, { "segments", L["Segmented"] }, { "mono", L["Mono bar"] },
    { "number", L["Number"] } }

local function StylePicker(page)
    local row = CreateFrame("Frame", nil, page.canvas)
    row:SetSize(FULL, 96)
    local cards, width = {}, math.floor((FULL - 3 * 8) / 4)
    for i, style in ipairs(STYLES) do
        local card = K.FlatButton(row, style[2], width, 96, function()
            ns.Set("TimerStyle", style[1])
            row:Refresh()
        end)
        card:SetPoint("TOPLEFT", (i - 1) * (width + 8), 0)
        card.text:ClearAllPoints()
        card.text:SetPoint("BOTTOM", 0, 8)
        card:SetScript("OnMouseDown", nil)
        card:SetScript("OnMouseUp", nil)
        local preview = ns.CastTimer.NewDisplay(card, style[1])
        preview:SetScale(style[1] == "segments" and 0.5 or (style[1] == "mono" and 1 or 0.9))
        preview:SetPoint("CENTER", card, "CENTER", 0, 10)
        preview:Set(0.6, 12.4)
        cards[i] = card
    end
    function row:Refresh()
        local current = ns.Get("TimerStyle")
        for i, card in ipairs(cards) do
            local on = STYLES[i][1] == current
            card:SetActive(false)
            if on then
                if current == "mono" then card.border:SetColor(0.7, 0.72, 0.72, 1)
                else card.border:SetColor(AC[1], AC[2], AC[3], 1) end
            end
        end
    end
    page:Add(row, 96, true)
end

Settings("timers", L["Cast Timers"], 3, function(page)
    page:Section(L["Cast Timers"], L["A countdown that follows the pointer while your line is out."])
    StylePicker(page)
    page:Options("timers")
end)

Settings("watcher", L["Fish Watcher"], 4, function(page)
    page:Section(L["Fish Watcher"], L["The on-screen catch list and the fishing dashboard."])
    page:Options("watcher")
end)

Settings("fun", L["Fishing Fun"], 5, function(page)
    page:Section(L["Fishing Fun"], L["Extras, quests and the fishing contest."])
    page:Options("fun")
end)

Settings("macros", L["Macros"], 6, function(page)
    page:Section(L["Macros"], L["Bind 'Go fishing' in Key Bindings, or place the macro on a bar."])
    page:Options("macros")
    local button = K.FlatButton(page.canvas, L["Create or update macro"], 200, 28, function()
        ns.RunCommand("macro")
    end)
    page:Add(button, 28, true)
end)

---------------------------------------------------------------- about
Window:SetPage({ key = "about", section = "about", label = L["About"], order = 1, build = function(page)
    local card = CreateFrame("Frame", nil, page.canvas)
    card:SetSize(FULL, 420)
    local wash = K.Tex(card, "BACKGROUND")
    wash:SetAllPoints()
    K.SetGradient(wash, "VERTICAL", AC[1], AC[2], AC[3], 0, AC[1], AC[2], AC[3], 0.14)
    local logo = card:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(ns.media .. "Catchy-Logo")
    logo:SetSize(128, 128)
    logo:SetPoint("TOP", 0, -24)
    local y = -166
    local function Line(size, color, text, gap)
        local line = K.Text(card, size, color)
        line:SetPoint("TOP", 0, y)
        line:SetWidth(FULL - 40)
        line:SetJustifyH("CENTER")
        line:SetText(text)
        y = y - (gap or size + 14)
    end
    Line(24, C.text, ns.title)
    Line(12, C.muted, L["Easier casting, tidy catch records and a clear view of your waters."])
    Line(12, AC, string.format(L["Version %s"], ns.version))
    Line(13, C.text, L["made by -allie"] .. "  |TInterface\\COMMON\\friendship-heart:20:20|t", 40)
    Line(11, C.muted, L["Copyright © 2026 allie."])
    Line(11, C.muted, L["Interface font: Inter, SIL Open Font License 1.1."])
    page:Add(card, 420, true)
end })
