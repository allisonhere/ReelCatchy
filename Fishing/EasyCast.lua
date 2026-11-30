-- Double-click casting through a secure button that briefly borrows a mouse button.
local _, ns = ...
local L, Api, Tackle = ns.L, ns.Api, ns.Tackle

local Easy = {}
ns.EasyCast = Easy

local BUTTON_NAME = "ReelCatchyCastButton"
local MOUSE = { RightButton = "BUTTON2", MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }
local MIN_GAP, MAX_GAP, LOOT_GAP = 0.04, 0.4, 0.6

local button
local lastPress, lootedAt, looting, armed = nil, nil, false, false
local firstCastDone = false
local gates = {}

-- gate(action) may return "veto" to cancel the click, or a replacement action.
function Easy:AddGate(fn) gates[#gates + 1] = fn end

---------------------------------------------------------------- secure button
local function Release()
    if armed and not Api.InCombat() then
        ClearOverrideBindings(button)
        armed = false
    end
end

local function Configure(action)
    for _, key in ipairs({ "type", "spell", "action", "item", "toy", "macrotext", "target-slot" }) do
        button:SetAttribute(key, nil)
    end
    if action.kind == "item" then
        button:SetAttribute("type", "item")
        button:SetAttribute("item", "item:" .. action.id)
        button:SetAttribute("target-slot", action.slot)
    elseif action.kind == "toy" then
        button:SetAttribute("type", "toy")
        button:SetAttribute("toy", action.id)
    elseif action.kind == "macro" then
        button:SetAttribute("type", "macro")
        button:SetAttribute("macrotext", action.text)
    elseif action.kind == "action" then
        button:SetAttribute("type", "action")
        button:SetAttribute("action", action.slot)
    else
        button:SetAttribute("type", "spell")
        button:SetAttribute("spell", action.name)
    end
    button.pending = action
end

local function FishingActionSlot()
    if not GetActionInfo then return end
    local name = ns.Channel.SpellName()
    for slot = 1, 180 do
        local kind, id = GetActionInfo(slot)
        if kind == "spell" and (id == ns.Channel.SPELL or Api.SpellName(id) == name) then return slot end
    end
end

function Easy:CastAction()
    if ns.Get("CastFromBar") then
        local slot = FishingActionSlot()
        if slot then return { kind = "action", slot = slot, cast = true } end
    end
    return { kind = "spell", name = ns.Channel.SpellName(), cast = true }
end

-- The planned item, else a cast. Returns nil when the click should do nothing.
function Easy:NextAction()
    local action = ns.Planner:Next()
    if action == "wait" then return nil end
    action = action or self:CastAction()
    for _, gate in ipairs(gates) do
        local result = ns.Safe(gate, action)
        if result == "veto" then return nil end
        action = result or action
    end
    return action
end

---------------------------------------------------------------- conditions
local MODIFIERS = { shift = "IsShiftKeyDown", ctrl = "IsControlKeyDown", alt = "IsAltKeyDown" }

local function ModifierHeld()
    local wanted = ns.Get("CastModifier")
    if wanted == "none" then return true end
    if ns.Get("ModifierFirstOnly") and firstCastDone and ns.Mode.on then return true end
    local check = _G[MODIFIERS[wanted]]
    return check and check() and true or false
end

function Easy.ReadyToFish()
    return ns.Get("CastWithoutPole") or Tackle.IsDressed(ns.Get("PartialGear"))
end

-- true, or false and a short reason.
function Easy:CanCast()
    if not ns.Get("EasyCast") then return false, "off" end
    if Api.InCombat() then return false, "combat" end
    if not ModifierHeld() then return false, "modifier" end
    if not self.ReadyToFish() then return false, "gear" end
    if Api.IsCasting() then return false, "casting" end
    local channel = Api.Channel()
    if channel and not ns.Channel.Current() then return false, "casting" end
    if IsMounted and IsMounted() then
        if not ns.Get("CastMounted") then return false, "mounted" end
        if IsFlying and IsFlying() and not ns.Get("CastFlying") then return false, "flying" end
    end
    if Api.AddOnEnabled("FishingAce") then return false, "otheraddon" end
    return true
end

local function OverWorld()
    if GetMouseFoci then
        local focus = GetMouseFoci()[1]
        return focus == nil or focus == WorldFrame
    end
    if GetMouseFocus then
        local focus = GetMouseFocus()
        return focus == nil or focus == WorldFrame
    end
    return true
end

local function OverBobber()
    return ns.Channel.TooltipTitle() == ns.Channel.BobberName()
end

-- Records a press and reports whether it completes a double-click.
function Easy:DoublePress(now)
    local previous = lastPress
    lastPress = now
    if looting or not previous then return false end
    local window = (lootedAt and now - lootedAt < 1) and LOOT_GAP or MAX_GAP
    local gap = now - previous
    if gap < MIN_GAP or gap > window then return false end
    lastPress = nil
    return true
end

function Easy:Press(mouse)
    if mouse ~= ns.Get("CastButton") or not button then return end
    if not OverWorld() or OverBobber() then
        lastPress = nil
        return
    end
    if not self:DoublePress(GetTime()) or not self:CanCast() then return end
    local action = self:NextAction()
    if not action then return end
    if IsMouselooking and IsMouselooking() then MouselookStop() end
    Configure(action)
    SetOverrideBindingClick(button, true, MOUSE[mouse], BUTTON_NAME)
    armed = true
    C_Timer.After(1, Release)
end

function Easy:AfterClick(action)
    Release()
    if not action then return end
    ns.Planner:Consume(action)
    if action.cast then
        self.clickedAt = GetTime()
        self.firstLootPending = true
        firstCastDone = true
    end
    ns.Emit("click", action)
end

local function CreateButton()
    if button or Api.InCombat() then return end
    button = CreateFrame("Button", BUTTON_NAME, UIParent, "SecureActionButtonTemplate")
    button:SetSize(1, 1)
    button:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetScript("PostClick", function(self, _, down)
        if down then return end
        local action = self.pending
        self.pending = nil
        Easy:AfterClick(action)
    end)
    Easy.button = button
end

ns.Listen("login", CreateButton)
ns.On("GLOBAL_MOUSE_DOWN", function(mouse) if ns.char then Easy:Press(mouse) end end)
ns.On("PLAYER_REGEN_DISABLED", Release)
ns.On("PLAYER_REGEN_ENABLED", function()
    CreateButton()
    Release()
end)
ns.On("LOOT_OPENED", function() looting = true end)
ns.On("LOOT_CLOSED", function() looting, lootedAt = false, GetTime() end)
ns.Listen("fishing:stop", function() firstCastDone = false end)

ns.Option({ key = "EasyCast", default = true, page = "casting", kind = "toggle",
    label = L["Cast by double-clicking the world"] })
ns.Option({ key = "CastButton", default = "RightButton", page = "casting", kind = "choice", parent = "EasyCast",
    label = L["Mouse button"], choices = {
        { "RightButton", L["Right button"] }, { "MiddleButton", L["Middle button"] },
        { "Button4", L["Button 4"] }, { "Button5", L["Button 5"] } } })
ns.Option({ key = "CastModifier", default = "none", page = "casting", kind = "choice", parent = "EasyCast",
    label = L["Required modifier key"], choices = {
        { "none", L["None"] }, { "shift", L["Shift"] }, { "ctrl", L["Ctrl"] }, { "alt", L["Alt"] } } })
ns.Option({ key = "ModifierFirstOnly", default = false, page = "casting", kind = "toggle", parent = "EasyCast",
    label = L["Only require the modifier for the first cast"] })
ns.Option({ key = "CastWithoutPole", default = false, page = "casting", kind = "toggle", parent = "EasyCast",
    label = L["Cast without a pole equipped"] })
ns.Option({ key = "PartialGear", default = false, page = "casting", kind = "toggle", parent = "EasyCast",
    label = L["Partial fishing gear counts as ready"] })
ns.Option({ key = "CastFromBar", default = false, page = "casting", kind = "toggle", parent = "EasyCast",
    label = L["Cast with the action bar Fishing button"] })
ns.Option({ key = "CastMounted", default = false, page = "casting", kind = "toggle", parent = "EasyCast",
    label = L["Allow casting while mounted"] })
ns.Option({ key = "CastFlying", default = false, page = "casting", kind = "toggle", parent = "CastMounted",
    label = L["Allow casting while flying"] })
