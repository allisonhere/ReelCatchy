-- When the Tempus addon is present, follow its accent colour and list our pages in its
-- settings window.
local _, ns = ...
local L = ns.L

local Host = {}

local PLUGIN, PREFIX = "catchy", "catchy_"
-- Tempus groups profession tools in one "Professions" sidebar section. Older Tempus versions do not have it,
-- so it is added here when missing; our pages sit after Tempus's own (their orders start at 1).
local SECTION, SECTION_LABEL, FIRST_ORDER = "professions", "Professions", 10
local T -- the Tempus table, once registered

function Host:Active()
    return T ~= nil and T.Options ~= nil and (not T.PluginEnabled or T:PluginEnabled(PLUGIN))
end

local function Frame() return _G.TempusOptionsFrame end

-- The key of our page that Tempus is showing, or nil.
function Host:Current()
    local frame = Frame()
    local key = T and T.Options and T.Options.current
    if not (frame and frame:IsShown() and key) then return nil end
    return string.match(key, "^" .. PREFIX .. "(.+)$")
end

-- Bring the selected sidebar entry into view. Tempus keeps its sidebar private, so it is
-- found among the window's children; if that changes, nothing happens.
local function Reveal()
    local frame = Frame()
    if not (frame and frame.GetChildren) then return end
    for _, side in ipairs({ frame:GetChildren() }) do
        for _, nav in ipairs({ side:GetChildren() }) do
            if nav.child and nav.items and nav.SetVerticalScroll then
                for _, item in ipairs(nav.items) do
                    if item.selected and item:IsShown() then
                        local y = select(5, item:GetPoint(1)) or 0
                        local range = math.max(0, nav.child:GetHeight() - nav:GetHeight())
                        local wanted = -y - nav:GetHeight() / 2
                        nav:SetVerticalScroll(math.max(0, math.min(range, wanted)))
                        return
                    end
                end
            end
        end
    end
end

function Host:Open(key)
    T.Options:Open(PREFIX .. key)
    C_Timer.After(0, function() ns.Safe(Reveal) end)
end

function Host:Close()
    local frame = Frame()
    if frame then frame:Hide() end
end

function Host:Refresh()
    if self:Current() and T.Options.Refresh then T.Options:Refresh() end
end

-- Present a Tempus page to our page builders.
local Shim = setmetatable({}, { __index = function(_, key) return ns.Window.PageMethods[key] end })
Shim.__index = Shim

function Shim:Break() self.host:Newline() end

function Shim:Add(widget, height, full)
    widget.Refresh = widget.Refresh or function() end -- Tempus refreshes every widget
    self.host:Add(widget, height, full)
end

function Shim:Section(title, description) self.host:Section(title, description) end
function Shim:Refresh() self.host:Refresh() end

function Host.Wrap(hostPage)
    return setmetatable({ host = hostPage, canvas = hostPage.frame, count = 0 }, Shim)
end

local function Follow()
    local c = T.accent
    if c then ns.Kit.SetAccent(c[1], c[2], c[3]) end
end

local function Register()
    local tempus = _G.Tempus
    if type(tempus) ~= "table" then return end
    if tempus.Style and tempus.Style.OnAccent then
        T = tempus
        tempus.Style.OnAccent(Follow)
    elseif tempus.accent then
        T = tempus
        Follow()
    end
    if not (tempus.RegisterPage and tempus.RegisterPlugin and tempus.pageSections) then return end
    T = tempus

    local listed = false
    for _, section in ipairs(T.pageSections) do listed = listed or section.key == SECTION end
    if not listed then table.insert(T.pageSections, { key = SECTION, label = SECTION_LABEL }) end
    T:RegisterPlugin(PLUGIN, { label = "Catchy", desc = L["Show Reel Catchy's pages in this window."] })
    for order, def in ipairs(ns.Window:Pages()) do -- already in section, then page, order
        T:RegisterPage(SECTION, { key = PREFIX .. def.key, label = "Catchy: " .. def.label, order = FIRST_ORDER + order, plugin = PLUGIN,
            build = function(hostPage) def.build(Host.Wrap(hostPage)) end })
    end
    if T.Options and T.Options.Select and hooksecurefunc then
        hooksecurefunc(T.Options, "Select", function()
            local key = Host:Current()
            if key then ns.char.lastPage = key end
        end)
    end
    ns.Tempus = Host
end

ns.Listen("login", Register)
