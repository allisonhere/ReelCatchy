-- Coordinates the different ways of swapping into fishing gear.
local _, ns = ...
local L, Api, Tackle = ns.L, ns.Api, ns.Tackle

local Switcher = {}
ns.Switcher = Switcher

local NONE = "none"
local order, byKey = {}, {}

-- def = { key, name, priority, available(), select(), switch() -> true on, false off, nil failed (reason) }
function Switcher:Register(def)
    byKey[def.key] = def
    order[#order + 1] = def
    table.sort(order, function(a, b) return (a.priority or 9) < (b.priority or 9) end)
end

function Switcher:List()
    local list = {}
    for _, def in ipairs(order) do
        if not def.available or def.available() then list[#list + 1] = def end
    end
    return list
end

-- The saved choice, else the best available switcher.
function Switcher:Current()
    local list = self:List()
    local saved = ns.char and ns.char.switcher
    for _, def in ipairs(list) do if def.key == saved then return def end end
    for _, def in ipairs(list) do if def.key ~= NONE then return def end end
    return byKey[NONE]
end

function Switcher:Choose(key)
    local def = byKey[key]
    if not def then return end
    ns.char.switcher = key
    if def.select then ns.Safe(def.select) end
    ns.Emit("option", "switcher", key)
end

function Switcher:IsUsable()
    return self:Current().key ~= NONE
end

local function Verify(wantPole, tries)
    if Tackle.HasPole() == wantPole or tries <= 0 then
        ns.Mode.EquipmentChanged()
        if wantPole and Tackle.HasPole() and ns.Get("GearStartsFishing") then ns.Mode:Start() end
    else
        C_Timer.After(0.3, function() Verify(wantPole, tries - 1) end)
    end
end

function Switcher:Switch()
    if Api.InCombat() then
        ns.Alert(L["Gear cannot be changed during combat."])
        return false
    end
    local def = self:Current()
    if def.key == NONE then
        ns.Alert(L["Choose a gear switcher on the Outfits page first."])
        return false
    end
    local ok, result, reason = pcall(def.switch)
    if not ok then
        ns.Print(L["Gear swap failed: %s"], tostring(result))
        return false
    end
    if result == nil then
        if reason then ns.Alert(reason) end
        return false
    end
    Verify(result, 10)
    return true
end

Switcher:Register({ key = NONE, name = L["None"], priority = 99, switch = function() end })

ns.AddCommand("switch", "switch", L["swap fishing gear on or off"], function() Switcher:Switch() end)
