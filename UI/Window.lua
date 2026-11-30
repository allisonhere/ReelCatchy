-- The main window: header, sidebar and a scrolling two-column page area.
local _, ns = ...
local L = ns.L
local K = ns.Kit
local C, AC = K.C, K.AC

local Window = {}
ns.Window = Window

local WIDTH, HEIGHT, HEADER, SIDEBAR = 860, 600, 66, 196
local VIEW_W, VIEW_H = WIDTH - SIDEBAR, HEIGHT - HEADER
local FULL = K.COL_W * 2 + K.COL_GAP

local SECTIONS = { { key = "fishing", label = L["Fishing"] }, { key = "settings", label = L["Settings"] },
    { key = "about" } }

local pages, byKey = {}, {}
local frame, scroll, thumb, current

-- def = { key, section, label, order, heavy, build(page), signature() }
function Window:SetPage(def)
    byKey[def.key] = def
    pages[#pages + 1] = def
    local rank = {}
    for i, section in ipairs(SECTIONS) do rank[section.key] = i end
    table.sort(pages, function(a, b)
        if a.section ~= b.section then return rank[a.section] < rank[b.section] end
        return a.order < b.order
    end)
end

function Window:Pages() return pages end

---------------------------------------------------------------- page builder
local Page = {}
Page.__index = Page

local function NewPage(parent)
    local canvas = CreateFrame("Frame", nil, parent)
    canvas:SetSize(VIEW_W, 10)
    return setmetatable({ canvas = canvas, y = K.MARGIN, column = 1, rowHeight = 0, widgets = {}, count = 0 }, Page)
end

function Page:Break()
    if self.column > 1 then
        self.y = self.y + self.rowHeight
        self.column, self.rowHeight = 1, 0
    end
end

function Page:Add(widget, height, full)
    if full then self:Break() end
    widget:SetParent(self.canvas)
    widget:ClearAllPoints()
    local x = K.MARGIN + (self.column - 1) * (K.COL_W + K.COL_GAP)
    widget:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", x + (widget.indent or 0), -self.y)
    widget:Show()
    self.widgets[#self.widgets + 1] = widget
    self.rowHeight = math.max(self.rowHeight, height + 8)
    if full or self.column == 2 then
        self.y = self.y + self.rowHeight
        self.column, self.rowHeight = 1, 0
    else
        self.column = 2
    end
end

function Page:Section(title, description)
    self:Break()
    local band = CreateFrame("Frame", nil, self.canvas)
    local height = description and 50 or 30
    band:SetSize(FULL, height)
    local art = band:CreateTexture(nil, "BACKGROUND")
    art:SetTexture(ns.media .. "DepthContours")
    art:SetAllPoints()
    art:SetTexCoord(0, 1, 0.3, 0.7)
    art:SetAlpha(0.18)
    local head = K.Text(band, 16, AC)
    head:SetPoint("TOPLEFT", 0, -6)
    head:SetText(title)
    if description then
        local sub = K.Text(band, 11, C.muted)
        sub:SetPoint("TOPLEFT", 0, -28)
        sub:SetWidth(FULL)
        sub:SetText(description)
    end
    self:Add(band, height, true)
end

-- Add every visible option of a settings page. An option and its children share a
-- column; children are indented.
function Page:Options(key)
    local groups = {}
    for _, entry in ipairs(ns.Options:ForPage(key)) do
        if ns.Options:Visible(entry.def) then
            if entry.depth == 0 or #groups == 0 then groups[#groups + 1] = {} end
            table.insert(groups[#groups], entry)
        end
    end
    local function Build(parent, entry, width)
        local indent = entry.depth * 18
        local control = ns.Controls[entry.def.kind](parent, entry.def, width - indent)
        control.indent = indent
        self.count = self.count + 1
        return control
    end
    for _, group in ipairs(groups) do
        if #group == 1 then
            local control = Build(self.canvas, group[1], K.COL_W)
            self:Add(control, control.height)
        else
            local box = CreateFrame("Frame", nil, self.canvas)
            box:SetSize(K.COL_W, 10)
            local y, children = 0, {}
            for _, entry in ipairs(group) do
                local control = Build(box, entry, K.COL_W)
                control:SetPoint("TOPLEFT", control.indent, -y)
                y = y + control.height + 4
                children[#children + 1] = control
            end
            box:SetHeight(y)
            function box:Refresh() for _, child in ipairs(children) do child:Refresh() end end
            self:Add(box, y)
        end
    end
end

function Page:Finish()
    self:Break()
    self.height = self.y + K.MARGIN
    self.canvas:SetHeight(self.height)
end

function Page:Refresh()
    for _, widget in ipairs(self.widgets) do
        if widget.Refresh then ns.Safe(widget.Refresh, widget) end
    end
end

-- Which option controls a page would show; a change means it must be rebuilt.
local function Signature(def)
    local parts = {}
    for _, entry in ipairs(ns.Options:ForPage(def.key)) do
        if ns.Options:Visible(entry.def) then parts[#parts + 1] = entry.def.key end
    end
    if def.signature then parts[#parts + 1] = def.signature() end
    return table.concat(parts, ",")
end

local function Build(def)
    local signature = not def.heavy and Signature(def) or ""
    local page = def.page
    if page and page.signature == signature then return page end
    if page then page.canvas:Hide() end
    page = NewPage(scroll)
    local ok, err = pcall(def.build, page)
    if not ok then
        ns.Print(L["The %s page could not be built: %s"], def.label, tostring(err))
        local message = K.Text(page.canvas, 13, C.bad)
        message:SetPoint("TOPLEFT", K.MARGIN, -K.MARGIN)
        message:SetText(L["This page could not be shown."])
        signature = nil -- try again next time
    end
    page:Finish()
    page.signature = signature
    def.page = page
    return page
end
Window.BuildPage = Build
Window.PageMethods = Page -- shared with the Tempus host

---------------------------------------------------------------- frame
local function UpdateThumb()
    local page = current and byKey[current].page
    if not page then return end
    local most = math.max(0, page.height - VIEW_H)
    thumb:SetShown(most > 0)
    if most > 0 then
        local size = math.max(30, VIEW_H * VIEW_H / page.height)
        thumb:SetHeight(size)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", -3,
            -(VIEW_H - size) * (scroll:GetVerticalScroll() / most))
    end
end

local sidebar = { collapsed = {}, rows = {} }

local function LayoutSidebar()
    for _, row in ipairs(sidebar.rows) do row:Hide() end
    local y, used = 10, 0
    local function Row()
        used = used + 1
        local row = sidebar.rows[used]
        if not row then
            row = CreateFrame("Button", nil, sidebar.frame)
            row:SetSize(SIDEBAR, 28)
            row.tint = K.Tex(row, "BACKGROUND", C.card)
            row.tint:SetAllPoints()
            row.bar = K.Tex(row, "ARTWORK", AC)
            row.bar:SetSize(3, 28)
            row.bar:SetPoint("LEFT")
            row.text = K.Text(row, 12)
            row.sign = K.Text(row, 13, C.muted)
            row.sign:SetPoint("RIGHT", -14, 0)
            row:SetScript("OnEnter", function(self) self.tint:SetAlpha(1) end)
            row:SetScript("OnLeave", function(self) self.tint:SetAlpha(self.selected and 1 or 0) end)
            sidebar.rows[used] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:Show()
        y = y + 30
        return row
    end
    local function Entry(def, indent)
        local row = Row()
        row.selected = def.key == current
        row.bar:SetShown(row.selected)
        row.tint:SetAlpha(row.selected and 1 or 0)
        row.text:SetPoint("LEFT", indent, 0)
        row.text:SetText(def.label)
        row.text:SetTextColor(unpack(row.selected and C.text or C.muted))
        row.sign:SetText("")
        row:SetScript("OnClick", function() Window:Show(def.key) end)
    end
    for _, section in ipairs(SECTIONS) do
        if section.label then
            local row = Row()
            row.selected = false
            row.bar:Hide()
            row.tint:SetAlpha(0)
            row.text:SetPoint("LEFT", 14, 0)
            row.text:SetText(section.label)
            row.text:SetTextColor(AC[1], AC[2], AC[3])
            local closed = sidebar.collapsed[section.key]
            row.sign:SetText(closed and "+" or "-")
            row:SetScript("OnClick", function()
                sidebar.collapsed[section.key] = not closed
                LayoutSidebar()
            end)
        end
        if not sidebar.collapsed[section.key] then
            for _, def in ipairs(pages) do
                if def.section == section.key then Entry(def, section.label and 28 or 14) end
            end
        end
    end
end

local function Create()
    if frame then return end
    frame = CreateFrame("Frame", "ReelCatchyWindow", UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:Hide()
    K.Tex(frame, "BACKGROUND", C.bg):SetAllPoints()
    K.Border(frame)
    K.RestorePoint(frame, "window", { "CENTER", 0, 0 })
    if UISpecialFrames then table.insert(UISpecialFrames, "ReelCatchyWindow") end

    local header = CreateFrame("Frame", nil, frame)
    header:SetSize(WIDTH, HEADER)
    header:SetPoint("TOPLEFT")
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() frame:StartMoving() end)
    header:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        K.SavePoint(frame, "window")
    end)
    K.Tex(header, "BACKGROUND", C.panel):SetAllPoints()
    local art = header:CreateTexture(nil, "BORDER")
    art:SetTexture(ns.media .. "DepthContours")
    art:SetAllPoints()
    art:SetAlpha(0.3)
    local logo = header:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(ns.media .. "Catchy-Logo")
    logo:SetSize(50, 50)
    logo:SetPoint("LEFT", 14, 0)
    local title = K.Text(header, 22)
    title:SetPoint("TOPLEFT", 76, -13)
    title:SetText(ns.title)
    local sub = K.Text(header, 10, AC)
    sub:SetPoint("TOPLEFT", 77, -42)
    sub:SetText(string.format(L["FISHING ASSISTANT · v%s"], ns.version))
    local close = K.FlatButton(header, "X", 28, 26, function() frame:Hide() end)
    close:SetPoint("RIGHT", -16, 0)

    sidebar.frame = CreateFrame("Frame", nil, frame)
    sidebar.frame:SetSize(SIDEBAR, VIEW_H)
    sidebar.frame:SetPoint("BOTTOMLEFT")
    K.Tex(sidebar.frame, "BACKGROUND", C.side):SetAllPoints()
    local footer = K.Text(sidebar.frame, 10, C.muted)
    footer:SetPoint("BOTTOMLEFT", 14, 12)
    footer:SetText(L["/catchy  ·  /ca help"])

    scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetSize(VIEW_W, VIEW_H)
    scroll:SetPoint("BOTTOMRIGHT")
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local page = current and byKey[current].page
        if not page then return end
        local most = math.max(0, page.height - VIEW_H)
        self:SetVerticalScroll(math.max(0, math.min(most, self:GetVerticalScroll() - delta * 40)))
        UpdateThumb()
    end)
    thumb = K.Accent(K.Tex(frame, "OVERLAY"), 0.6)
    thumb:SetWidth(3)
    frame:SetScript("OnHide", K.CloseMenu)
end

---------------------------------------------------------------- navigation
local function Host() return ns.Tempus and ns.Tempus:Active() and ns.Tempus or nil end

function Window:IsShown()
    local host = Host()
    if host then return host:Current() ~= nil end
    return frame ~= nil and frame:IsShown()
end

function Window:Current()
    local host = Host()
    if host then return host:Current() end
    return current
end

local function LastPage()
    local saved = ns.char and ns.char.lastPage
    return saved and byKey[saved] and saved or "general"
end

function Window:Show(key)
    key = key and byKey[key] and key or LastPage()
    local host = Host()
    if host then
        if frame then frame:Hide() end
        ns.char.lastPage = key
        host:Open(key)
        return
    end
    Create()
    local def = byKey[key]
    if current and byKey[current].page then byKey[current].page.canvas:Hide() end
    K.CloseMenu()
    current, ns.char.lastPage = key, key
    local page = Build(def)
    scroll:SetScrollChild(page.canvas)
    page.canvas:Show()
    scroll:SetVerticalScroll(0)
    LayoutSidebar()
    frame:Show()
    page:Refresh()
    UpdateThumb()
end

-- Toggling the page that is already showing closes the window.
function Window:Toggle(key)
    if self:IsShown() and (not key or key == self:Current()) then
        local host = Host()
        if host then host:Close() else frame:Hide() end
    else
        self:Show(key)
    end
end

-- Re-read values; rebuild the page if the set of visible options changed.
function Window:Refresh()
    if not self:IsShown() then return end
    local host = Host()
    if host then return host:Refresh() end
    local def = byKey[current]
    local offset = scroll:GetVerticalScroll()
    local old = def.page
    local page = Build(def)
    if page ~= old then
        scroll:SetScrollChild(page.canvas)
        page.canvas:Show()
        scroll:SetVerticalScroll(offset)
    end
    page:Refresh()
    UpdateThumb()
end

ns.Listen("window:toggle", function() Window:Toggle() end)
ns.Listen("accent", function()
    if frame and frame:IsShown() then
        LayoutSidebar()
        Window:Refresh()
    end
end)
ns.Listen("option", function() Window:Refresh() end)

local BINDINGS = {
    toggle = function() Window:Toggle() end,
    locations = function() Window:Toggle("locations") end,
    settings = function() Window:Toggle("general") end,
    switch = function() ns.Switcher:Switch() end,
}
function ReelCatchy_Key(which) if ns.char and BINDINGS[which] then BINDINGS[which]() end end

ns.AddCommand("settingscheck", "settingscheck", L["developer: count controls per settings page"], function()
    Create()
    for _, def in ipairs(pages) do
        if not def.heavy then ns.Print("%s: %d", def.label, Build(def).count) end
    end
end)
