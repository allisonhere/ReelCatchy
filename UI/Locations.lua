-- The locations browser: a collapsible tree built from the catch database.
local _, ns = ...
local L, World = ns.L, ns.World
local K = ns.Kit
local C = K.C

local Locations = {}
ns.Locations = Locations

local ROWS, ROW_H, INDENT = 14, 26, 18
local WIDTH = K.COL_W * 2 + K.COL_GAP

local menuEntries = {}
-- Other modules add entries to a fish's right-click menu: fn(itemId) -> label, action.
function Locations:AddMenuEntry(fn) menuEntries[#menuEntries + 1] = fn end

local expanded = {}

local function FishNodes(items, parentTotal, key)
    local list = {}
    for id, count in pairs(items) do
        list[#list + 1] = { key = key .. "/" .. id, fish = id, name = ns.Catches:Name(id), count = count,
            parent = ns.Catches:IsCounted(id) and parentTotal or nil }
    end
    return list
end

-- view: "zones" (zone, subzone, fish), "subzones" (merged by name) or "fish".
function Locations.Tree(view)
    local Catches = ns.Catches
    local byCount = ns.Get("SortByCount")
    local roots = {}
    local function Sort(list) return Catches.Sort(list, byCount) end
    if view == "zones" then
        local grand = Catches:Totals()
        for _, zone in ipairs(Catches:Zones()) do
            local node = { key = "z" .. zone.mapId, name = zone.name, count = zone.total, parent = grand,
                children = {}, members = {} }
            for subKey, sub in pairs(zone.subs) do
                if next(sub.items) then
                    local key = node.key .. "/" .. subKey
                    local name = World.SubzoneName(subKey, sub.names)
                    table.insert(node.children, { key = key, name = name, count = sub.total, parent = zone.total,
                        children = Sort(FishNodes(sub.items, sub.total, key)) })
                    table.insert(node.members, name)
                end
            end
            Sort(node.children)
            if #node.children > 0 then roots[#roots + 1] = node end
        end
    elseif view == "subzones" then
        local merged = {}
        local grand = Catches:Totals()
        for _, zone in ipairs(Catches:Zones()) do
            for subKey, sub in pairs(zone.subs) do
                if next(sub.items) then
                    local name = World.SubzoneName(subKey, sub.names)
                    local node = merged[name]
                    if not node then
                        node = { key = "s" .. name, name = name, count = 0, parent = grand, items = {}, members = {} }
                        merged[name] = node
                        roots[#roots + 1] = node
                    end
                    node.count = node.count + (sub.total or 0)
                    table.insert(node.members, zone.name)
                    for id, count in pairs(sub.items) do node.items[id] = (node.items[id] or 0) + count end
                end
            end
        end
        for _, node in ipairs(roots) do node.children = Sort(FishNodes(node.items, node.count, node.key)) end
    else
        local grand = Catches:Totals()
        for id, entry in pairs(Catches:ByItem()) do
            local node = { key = "f" .. id, fish = id, name = Catches:Name(id), count = entry.total,
                parent = Catches:IsCounted(id) and grand or nil, children = {} }
            for _, place in ipairs(entry.places) do
                table.insert(node.children, { key = node.key .. "/" .. place.mapId .. place.subKey,
                    name = place.name, count = place.count, parent = entry.total, members = { place.zone } })
            end
            Sort(node.children)
            roots[#roots + 1] = node
        end
    end
    return Sort(roots)
end

-- Visible rows of a tree: { node, depth }.
function Locations.Flatten(tree, open)
    local rows = {}
    local function Walk(list, depth)
        for _, node in ipairs(list) do
            rows[#rows + 1] = { node = node, depth = depth }
            if node.children and open[node.key] then Walk(node.children, depth + 1) end
        end
    end
    Walk(tree, 0)
    return rows
end

local function Percent(node)
    if not node.parent or node.parent <= 0 then return nil end
    return math.floor(node.count * 100 / node.parent + 0.5)
end

local function Tooltip(row)
    local node = row.node
    if not node then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if node.fish then
        local _, link = ns.Api.ItemInfo(node.fish)
        if link then
            GameTooltip:SetHyperlink(link)
        else
            GameTooltip:SetText(node.name, 1, 1, 1)
            GameTooltip:AddLine(L["This item cannot be linked yet."], 0.6, 0.65, 0.62)
        end
        local item = ns.Catches:Item(node.fish)
        if item and item.quest then GameTooltip:AddLine(L["Quest item"], 1, 0.82, 0.3) end
    else
        GameTooltip:SetText(node.name, 1, 1, 1)
        if node.members then GameTooltip:AddLine(table.concat(node.members, ", "), 0.68, 0.77, 0.74, true) end
    end
    GameTooltip:AddLine(string.format(L["Caught here: %d"], node.count), 1, 1, 1)
    if node.fish then
        local entry = ns.Catches:ByItem()[node.fish]
        if entry then GameTooltip:AddLine(string.format(L["Caught in total: %d"], entry.total), 1, 1, 1) end
    end
    if Percent(node) then GameTooltip:AddLine(string.format(L["Share: %d%%"], Percent(node)), 0.68, 0.77, 0.74) end
    GameTooltip:Show()
end

local function FishMenu(row, id)
    local hidden = ns.Catches:IsHidden(id)
    local items = { { value = 0, label = hidden and L["Show in watcher"] or L["Hide in watcher"] } }
    local actions = { [0] = function() ns.Catches:SetHidden(id, not hidden) end }
    for _, fn in ipairs(menuEntries) do
        local label, action = fn(id)
        if label then
            items[#items + 1] = { value = #items, label = label }
            actions[#items - 1] = action
        end
    end
    K.OpenMenu(row, items, nil, function(value) actions[value]() end)
end

function Locations.Build()
    local box = CreateFrame("Frame")
    box:SetSize(WIDTH, 40 + ROWS * ROW_H + 8)
    local offset, rows = 0, {}

    local function View()
        if ns.char.locationView == "fish" then return "fish" end
        return ns.char.showZones == false and "subzones" or "zones"
    end

    local viewButton = K.FlatButton(box, "", 150, 26, function()
        ns.char.locationView = ns.char.locationView ~= "fish" and "fish" or nil
        offset = 0
        box:Refresh()
    end)
    viewButton:SetPoint("TOPLEFT")
    local zonesButton = K.FlatButton(box, "", 130, 26, function()
        if ns.char.showZones == false then ns.char.showZones = nil else ns.char.showZones = false end
        offset = 0
        box:Refresh()
    end)
    zonesButton:SetPoint("LEFT", viewButton, "RIGHT", 8, 0)
    local expandButton = K.FlatButton(box, "", 120, 26, function()
        local tree = Locations.Tree(View())
        local anyOpen = false
        for _, node in ipairs(tree) do anyOpen = anyOpen or expanded[node.key] end
        local function Walk(list)
            for _, node in ipairs(list) do
                expanded[node.key] = not anyOpen or nil
                if node.children then Walk(node.children) end
            end
        end
        Walk(tree)
        offset = 0
        box:Refresh()
    end)
    expandButton:SetPoint("TOPRIGHT")

    local buttons = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, box)
        row:SetSize(WIDTH - 10, ROW_H)
        row:SetPoint("TOPLEFT", 0, -34 - (i - 1) * ROW_H)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.stripe = K.Tex(row, "BACKGROUND", i % 2 == 0 and C.panel or C.side)
        row.stripe:SetAllPoints()
        row.hover = K.Tex(row, "BORDER", C.hover)
        row.hover:SetAllPoints()
        row.hover:Hide()
        row.sign = K.Text(row, 13, K.AC)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(18, 18)
        row.name = K.Text(row, 12)
        row.name:SetWordWrap(false)
        row.percent = K.Text(row, 11, C.muted)
        row.percent:SetPoint("RIGHT", -8, 0)
        row.percent:SetWidth(40)
        row.percent:SetJustifyH("RIGHT")
        row.count = K.Text(row, 12, C.gold)
        row.count:SetPoint("RIGHT", row.percent, "LEFT", -8, 0)
        row.count:SetWidth(54)
        row.count:SetJustifyH("RIGHT")
        row:SetScript("OnEnter", function(self) self.hover:Show() Tooltip(self) end)
        row:SetScript("OnLeave", function(self) self.hover:Hide() K.HideTooltip() end)
        row:SetScript("OnClick", function(self, button)
            local node = self.node
            if not node then return end
            if button == "RightButton" then
                if node.fish then FishMenu(self, node.fish) end
            elseif IsShiftKeyDown() and node.fish then
                local _, link = ns.Api.ItemInfo(node.fish)
                if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
            elseif node.children then
                expanded[node.key] = not expanded[node.key] or nil
                box:Refresh()
            end
        end)
        buttons[i] = row
    end

    local thumb = K.Accent(K.Tex(box, "OVERLAY"), 0.6)
    thumb:SetWidth(4)
    local empty = K.Text(box, 13, C.muted)
    empty:SetPoint("CENTER")
    empty:SetText(L["Nothing caught yet. Your fishing spots will appear here."])

    local function Draw()
        offset = math.max(0, math.min(offset, #rows - ROWS))
        for i, row in ipairs(buttons) do
            local entry = rows[i + offset]
            row.node = entry and entry.node
            row:SetShown(entry ~= nil)
            if entry then
                local node, x = entry.node, 8 + entry.depth * INDENT
                row.sign:ClearAllPoints()
                row.sign:SetPoint("LEFT", x, 0)
                row.sign:SetText(node.children and (expanded[node.key] and "-" or "+") or "")
                x = x + 14
                row.icon:SetShown(node.fish ~= nil)
                if node.fish then
                    row.icon:ClearAllPoints()
                    row.icon:SetPoint("LEFT", x, 0)
                    row.icon:SetTexture(ns.Catches:Icon(node.fish))
                    x = x + 24
                end
                row.name:ClearAllPoints()
                row.name:SetPoint("LEFT", x, 0)
                row.name:SetWidth(WIDTH - 10 - x - 120) -- room for the figures; long names truncate
                row.name:SetText(node.name)
                row.count:SetText(K.Compact(node.count))
                row.percent:SetText(Percent(node) and (Percent(node) .. "%") or "")
            end
        end
        local height = ROWS * ROW_H
        thumb:SetShown(#rows > ROWS)
        if #rows > ROWS then
            local size = math.max(24, height * ROWS / #rows)
            thumb:SetHeight(size)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPRIGHT", 0, -34 - (height - size) * offset / (#rows - ROWS))
        end
    end

    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta * 3
        Draw()
    end)

    -- Rebuild from the database, keeping the scroll position.
    function box:Refresh()
        local view = View()
        viewButton.text:SetText(view == "fish" and L["View: by fish"] or L["View: by place"])
        zonesButton:SetShown(view ~= "fish")
        zonesButton.text:SetText(ns.char.showZones == false and L["[ ] Show zones"] or L["[x] Show zones"])
        rows = Locations.Flatten(Locations.Tree(view), expanded)
        local anyOpen = false
        for _, entry in ipairs(rows) do anyOpen = anyOpen or entry.depth > 0 end
        expandButton.text:SetText(anyOpen and L["Collapse all"] or L["Expand all"])
        empty:SetShown(#rows == 0)
        Draw()
    end

    local function Changed() if box:IsVisible() then box:Refresh() end end
    ns.Listen("catch", Changed)
    ns.Listen("catches:changed", Changed)
    return box
end

ns.Window:SetPage({ key = "locations", section = "fishing", label = L["Locations"], order = 1, heavy = true,
    build = function(page)
        page:Section(L["Locations"], L["Where you have caught what."])
        local box = Locations.Build()
        page:Add(box, 40 + ROWS * ROW_H + 8, true)
    end })
