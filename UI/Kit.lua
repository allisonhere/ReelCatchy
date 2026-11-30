-- Colours, fonts and the small drawing helpers every panel is built from.
local _, ns = ...
local L = ns.L

local Kit = {}
ns.Kit = Kit

Kit.COL_W, Kit.COL_GAP, Kit.MARGIN = 280, 22, 22
Kit.WHITE = "Interface\\Buttons\\WHITE8X8"
Kit.FONT = ns.media .. "fonts\\Inter-SemiBold.ttf"

Kit.C = {
    bg = { 0.033, 0.082, 0.092 }, panel = { 0.051, 0.114, 0.125 }, side = { 0.035, 0.091, 0.103 },
    card = { 0.082, 0.173, 0.181 }, hover = { 0.116, 0.239, 0.235 }, field = { 0.022, 0.067, 0.078 },
    text = { 0.96, 0.94, 0.86 }, muted = { 0.68, 0.77, 0.74 }, line = { 0.45, 0.68, 0.62, 0.35 },
    gold = { 1.0, 0.82, 0.36 }, good = { 0.42, 0.87, 0.56 }, bad = { 0.94, 0.38, 0.34 },
    warn = { 1.0, 0.72, 0.25 },
}
Kit.AC = { 0.42, 0.87, 0.76 } -- accent; shared by reference

-- Regions painted in the accent are remembered, so a new accent can repaint them.
local accented = setmetatable({}, { __mode = "k" })

local function Paint(region, alpha)
    local c = Kit.AC
    if region.SetTextColor then region:SetTextColor(c[1], c[2], c[3], alpha)
    else region:SetVertexColor(c[1], c[2], c[3], alpha) end
end

function Kit.Accent(region, alpha)
    accented[region] = alpha or 1
    Paint(region, alpha or 1)
    return region
end

function Kit.SetAccent(r, g, b)
    Kit.AC[1], Kit.AC[2], Kit.AC[3] = r, g, b
    for region, alpha in pairs(accented) do Paint(region, alpha) end
    ns.Emit("accent")
end

function Kit.Tex(parent, layer, color, sublevel)
    local texture = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sublevel)
    texture:SetTexture(Kit.WHITE)
    if color == Kit.AC then Kit.Accent(texture)
    elseif color then texture:SetVertexColor(color[1], color[2], color[3], color[4] or 1) end
    return texture
end

function Kit.SetGradient(texture, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    texture:SetVertexColor(1, 1, 1, 1)
    if texture.SetGradient and CreateColor then
        texture:SetGradient(orientation, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
    else
        texture:SetVertexColor(r2, g2, b2, a2)
    end
end

function Kit.Font(fontString, size, flags)
    if not fontString:SetFont(Kit.FONT, size, flags or "") then
        fontString:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags or "")
    end
end

function Kit.Text(parent, size, color, flags)
    local text = parent:CreateFontString(nil, "OVERLAY")
    Kit.Font(text, size or 12, flags)
    color = color or Kit.C.text
    if color == Kit.AC then Kit.Accent(text)
    else text:SetTextColor(color[1], color[2], color[3], color[4] or 1) end
    text:SetJustifyH("LEFT")
    return text
end

-- A one pixel frame; returns an object with SetColor.
function Kit.Border(frame, color)
    local edges = {}
    local function Edge(a, b, horizontal)
        local edge = Kit.Tex(frame, "BORDER")
        edge:SetPoint(a)
        edge:SetPoint(b)
        if horizontal then edge:SetHeight(1) else edge:SetWidth(1) end
        edges[#edges + 1] = edge
    end
    Edge("TOPLEFT", "TOPRIGHT", true)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
    Edge("TOPLEFT", "BOTTOMLEFT")
    Edge("TOPRIGHT", "BOTTOMRIGHT")
    local border = {}
    function border:SetColor(r, g, b, a)
        for _, edge in ipairs(edges) do edge:SetVertexColor(r, g, b, a or 1) end
    end
    color = color or Kit.C.line
    border:SetColor(color[1], color[2], color[3], color[4])
    return border
end

function Kit.Tooltip(owner, title, ...)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, 1, 1)
    for i = 1, select("#", ...) do
        local line = select(i, ...)
        if line then GameTooltip:AddLine(line, 0.68, 0.77, 0.74, true) end
    end
    GameTooltip:Show()
end

function Kit.HideTooltip() if GameTooltip then GameTooltip:Hide() end end

function Kit.FlatButton(parent, label, width, height, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    button.bg = Kit.Tex(button, "BACKGROUND", Kit.C.card)
    button.bg:SetAllPoints()
    button.border = Kit.Border(button)
    button.text = Kit.Text(button, 12)
    button.text:SetPoint("CENTER")
    button.text:SetJustifyH("CENTER")
    button.text:SetText(label)
    local function Paint(self, hovering)
        local c = (self.active and { Kit.AC[1] * 0.45, Kit.AC[2] * 0.45, Kit.AC[3] * 0.45 })
            or (hovering and Kit.C.hover) or Kit.C.card
        self.bg:SetVertexColor(c[1], c[2], c[3], 1)
    end
    function button:SetActive(active)
        self.active = active and true or false
        Paint(self)
        local line = self.active and { Kit.AC[1], Kit.AC[2], Kit.AC[3], 0.9 } or Kit.C.line
        self.border:SetColor(line[1], line[2], line[3], line[4])
    end
    button:SetScript("OnEnter", function(self) Paint(self, true) end)
    button:SetScript("OnLeave", function(self) Paint(self) end)
    button:SetScript("OnMouseDown", function(self) self.text:SetPoint("CENTER", 0, -1) end)
    button:SetScript("OnMouseUp", function(self) self.text:SetPoint("CENTER", 0, 0) end)
    if onClick then button:SetScript("OnClick", onClick) end
    return button
end

function Kit.StyledEditBox(parent, width, height)
    local box = CreateFrame("EditBox", nil, parent)
    box:SetSize(width, height)
    box:SetAutoFocus(false)
    Kit.Font(box, 12)
    box:SetTextColor(Kit.C.text[1], Kit.C.text[2], Kit.C.text[3])
    box:SetTextInsets(8, 8, 0, 0)
    Kit.Tex(box, "BACKGROUND", Kit.C.field):SetAllPoints()
    local border = Kit.Border(box)
    box:SetScript("OnEditFocusGained", function() border:SetColor(Kit.AC[1], Kit.AC[2], Kit.AC[3], 0.95) end)
    box:SetScript("OnEditFocusLost", function()
        local c = Kit.C.line
        border:SetColor(c[1], c[2], c[3], c[4])
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

---------------------------------------------------------------- shared popup list
local ROWS, ROW_H = 10, 22
local menu

local function BuildMenu()
    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:RegisterForClicks("AnyUp")
    catcher:Hide()
    local list = CreateFrame("Frame", nil, catcher)
    list:SetFrameLevel(catcher:GetFrameLevel() + 5)
    list:EnableMouse(true)
    list:SetClampedToScreen(true)
    Kit.Tex(list, "BACKGROUND", Kit.C.field):SetAllPoints()
    Kit.Border(list)
    catcher.list, catcher.rows, catcher.offset = list, {}, 0
    catcher:SetScript("OnClick", function(self) self:Hide() end)
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, list)
        row:SetHeight(ROW_H)
        row:SetPoint("TOPLEFT", 2, -2 - (i - 1) * ROW_H)
        row:SetPoint("RIGHT", -2, 0)
        row.bg = Kit.Tex(row, "BACKGROUND", Kit.C.hover)
        row.bg:SetAllPoints()
        row.bg:Hide()
        row.mark = Kit.Tex(row, "ARTWORK", Kit.AC)
        row.mark:SetSize(3, ROW_H - 8)
        row.mark:SetPoint("LEFT", 3, 0)
        row.text = Kit.Text(row, 12)
        row.text:SetPoint("LEFT", 12, 0)
        row.text:SetPoint("RIGHT", -6, 0)
        row.text:SetWordWrap(false)
        row:SetScript("OnEnter", function(self) self.bg:Show() end)
        row:SetScript("OnLeave", function(self) self.bg:Hide() end)
        row:SetScript("OnClick", function(self)
            local item = self.item
            if not item then return end
            if catcher.multi then
                catcher.onSelect(item.value)
                catcher:Fill()
            else
                catcher:Hide()
                catcher.onSelect(item.value)
            end
        end)
        catcher.rows[i] = row
    end
    function catcher:Fill()
        local most = math.max(0, #self.items - ROWS)
        self.offset = math.max(0, math.min(self.offset, most))
        for i, row in ipairs(self.rows) do
            local item = self.items[i + self.offset]
            row.item = item
            row:SetShown(item ~= nil)
            if item then
                local on
                if self.multi then on = self.isOn(item.value) else on = item.value == self.current end
                row.text:SetText(item.label)
                row.mark:SetShown(on and true or false)
            end
        end
    end
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        catcher.offset = catcher.offset - delta
        catcher:Fill()
    end)
    return catcher
end

local function Open(anchor, items)
    menu = menu or BuildMenu()
    menu.items, menu.offset = items, 0
    local list = menu.list
    list:SetSize(math.max(190, anchor:GetWidth() or 0), 4 + ROW_H * math.max(1, math.min(ROWS, #items)))
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    return menu
end

-- items = { { value, label } }
function Kit.OpenMenu(anchor, items, current, onSelect)
    local m = Open(anchor, items)
    m.multi, m.current, m.onSelect = false, current, onSelect
    for i, item in ipairs(items) do
        if item.value == current then m.offset = math.max(0, i - ROWS) end
    end
    m:Fill()
    m:Show()
end

-- A menu that stays open; toggle(value) flips an entry.
function Kit.OpenMultiMenu(anchor, items, isOn, toggle)
    local m = Open(anchor, items)
    m.multi, m.isOn, m.onSelect = true, isOn, toggle
    m:Fill()
    m:Show()
end

function Kit.CloseMenu() if menu then menu:Hide() end end

---------------------------------------------------------------- floating panels
function Kit.SavePoint(frame, key)
    local point, _, relative, x, y = frame:GetPoint(1)
    ns.Branch("char", "points")[key] = { point, relative, x, y }
end

function Kit.RestorePoint(frame, key, default)
    local saved = ns.Branch("char", "points")[key]
    frame:ClearAllPoints()
    if saved then
        frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    else
        frame:SetPoint(default[1], UIParent, default[1], default[2], default[3])
    end
end

function Kit.Backdrop(frame, alpha)
    local c = Kit.C.bg
    frame.bg = Kit.Tex(frame, "BACKGROUND", { c[1], c[2], c[3], alpha or 0.9 })
    frame.bg:SetAllPoints()
    frame.border = Kit.Border(frame)
end

-- A small, draggable, screen-clamped HUD panel with a remembered position.
function Kit.FloatingPanel(name, width, height, key, default)
    local panel = CreateFrame("Frame", name, UIParent)
    panel:SetSize(width, height)
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        Kit.SavePoint(self, key)
    end)
    Kit.Backdrop(panel)
    Kit.RestorePoint(panel, key, default)
    return panel
end

---------------------------------------------------------------- item toast
local toast
function Kit.Toast(title, itemId, suffix)
    if not toast then
        toast = CreateFrame("Frame", "ReelCatchyToast", UIParent)
        toast:SetSize(280, 58)
        toast:SetPoint("TOP", 0, -210)
        toast:SetFrameStrata("HIGH")
        Kit.Backdrop(toast, 0.95)
        toast.title = Kit.Text(toast, 11, Kit.AC)
        toast.title:SetPoint("TOPLEFT", 56, -10)
        toast.icon = toast:CreateTexture(nil, "ARTWORK")
        toast.icon:SetSize(36, 36)
        toast.icon:SetPoint("LEFT", 10, 0)
        toast.name = Kit.Text(toast, 14)
        toast.name:SetPoint("TOPLEFT", 56, -28)
        toast.name:SetWidth(216)
        toast.name:SetWordWrap(false)
    end
    toast.token = (toast.token or 0) + 1
    local token = toast.token
    toast.title:SetText(title)
    toast.icon:SetTexture(ns.Catches:Icon(itemId))
    toast.name:SetText(ns.Catches:Name(itemId) .. (suffix and ("  " .. suffix) or ""))
    toast:Show()
    C_Timer.After(5, function() if toast.token == token then toast:Hide() end end)
end

-- "10k", "1.0m"
function Kit.Compact(n)
    if n >= 1000000 then return string.format("%.1fm", n / 1000000) end
    if n >= 10000 then return string.format("%dk", math.floor(n / 1000)) end
    return tostring(n)
end

-- hh:mm:ss, with days in front when needed
function Kit.Duration(seconds)
    seconds = math.floor(seconds or 0)
    local days = math.floor(seconds / 86400)
    local text = string.format("%02d:%02d:%02d", math.floor(seconds / 3600) % 24,
        math.floor(seconds / 60) % 60, seconds % 60)
    if days > 0 then return string.format(L["%dd "], days) .. text end
    return text
end
