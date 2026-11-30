-- The minimap button. Also published to data-broker displays when one is installed.
local _, ns = ...
local L = ns.L

local button

-- Left-click opens locations, or swaps gear when "click to swap" applies; Shift inverts.
local function Click(_, mouse)
    if mouse == "RightButton" then
        ns.Window:Toggle("general")
        return
    end
    local swap = ns.Get("ClickToSwap") and ns.Switcher:IsUsable()
    if IsShiftKeyDown and IsShiftKeyDown() then swap = not swap end
    if swap and ns.Switcher:IsUsable() then ns.Switcher:Switch() else ns.Window:Toggle("locations") end
end

local function Tooltip(owner)
    ns.Kit.Tooltip(owner, ns.title,
        ns.Get("ClickToSwap") and L["Left-click: swap gear (Shift: locations)"]
            or L["Left-click: locations (Shift: swap gear)"],
        L["Right-click: settings"])
end

local function Place()
    local angle = math.rad(ns.account.minimapAngle or 215)
    local radius = Minimap:GetWidth() / 2 + 6
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function Drag()
    local scale = Minimap:GetEffectiveScale()
    local x, y = GetCursorPosition()
    local cx, cy = Minimap:GetCenter()
    ns.account.minimapAngle = math.deg(math.atan2(y / scale - cy, x / scale - cx))
    Place()
end

local function Update()
    if not Minimap or not ns.account then return end
    if not button then
        button = CreateFrame("Button", "ReelCatchyMinimapButton", Minimap)
        button:SetSize(32, 32)
        button:SetFrameStrata("MEDIUM")
        button:SetFrameLevel(8)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:RegisterForDrag("LeftButton")
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetTexture(ns.media .. "Catchy-Minimap")
        icon:SetAllPoints()
        button:SetScript("OnClick", Click)
        button:SetScript("OnEnter", Tooltip)
        button:SetScript("OnLeave", ns.Kit.HideTooltip)
        button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", Drag) end)
        button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    end
    Place()
    button:SetShown(ns.Get("MinimapButton"))
end

ns.Listen("login", function()
    Update()
    local broker = LibStub and LibStub("LibDataBroker-1.1", true)
    if broker then
        broker:NewDataObject(ns.title, { type = "launcher", icon = ns.media .. "Catchy-Minimap",
            OnClick = Click, OnTooltipShow = function(tip) tip:AddLine(ns.title) end })
    end
end)

ns.Option({ key = "MinimapButton", default = true, page = "general", kind = "toggle", scope = "account",
    label = L["Show the minimap button"], onChange = Update })
ns.Option({ key = "ClickToSwap", default = false, page = "general", kind = "toggle",
    label = L["Left-click the minimap button to swap gear"],
    available = function() return ns.Switcher:IsUsable() end })
