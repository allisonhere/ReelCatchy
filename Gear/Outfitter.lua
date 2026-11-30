-- Swapping through the Outfitter addon, when it is installed.
local _, ns = ...
local L = ns.L

local worn -- the outfit this module put on

local function Present()
    local o = _G.Outfitter
    return type(o) == "table" and o.FindOutfitByName and o.WearOutfit and o.RemoveOutfit
        and o.WearingOutfit and true or false
end

local function Find()
    return Outfitter:FindOutfitByName(ns.Channel.SpellName())
end

local function Switch()
    local outfit = Find()
    if not outfit then
        return nil, string.format(L["Create an Outfitter outfit named '%s' first."], ns.Channel.SpellName())
    end
    if Outfitter:WearingOutfit(outfit) then
        Outfitter:RemoveOutfit(outfit)
        worn = nil
        return false
    end
    Outfitter:WearOutfit(outfit)
    worn = outfit
    return true
end

ns.On("PLAYER_REGEN_DISABLED", function()
    if worn and Present() then
        Outfitter:RemoveOutfit(worn)
        worn = nil
    end
end)

ns.Switcher:Register({ key = "outfitter", name = "Outfitter", priority = 4, available = Present, switch = Switch })
