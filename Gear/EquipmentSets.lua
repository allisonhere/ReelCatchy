-- Swapping through the game's own equipment sets. One set, named after the addon, holds
-- the fishing gear and ignores every slot that gear does not use.
local _, ns = ...
local L, Api, Tackle = ns.L, ns.Api, ns.Tackle

local SET_NAME = "Reel Catchy"
local ICON = 136245 -- fishing pole art

local function Sets() return C_EquipmentSet end

local function SetId()
    return Sets() and Sets().GetEquipmentSetID(SET_NAME)
end

local function IsWorn(id)
    local _, _, _, worn = Sets().GetEquipmentSetInfo(id)
    return worn == true
end

local function Delete(id) Sets().DeleteEquipmentSet(id) end

-- Equip the best gear, save it as the set once worn, then put the old gear back.
local function Create()
    if not Sets() or Api.InCombat() then return end
    local gear = Tackle.BestGear()
    if not next(gear) then
        ns.Alert(L["No fishing gear found."])
        return
    end
    local previous = {}
    for slot, item in pairs(gear) do
        previous[slot] = Api.WornLink(slot)
        Api.Equip(item.link, slot)
    end
    local function Save(tries)
        if Api.InCombat() then return end
        local ready = true
        for slot, item in pairs(gear) do
            if Api.WornId(slot) ~= Api.ItemId(item.link) then ready = false end
        end
        if not ready and tries > 0 then
            C_Timer.After(0.3, function() Save(tries - 1) end)
            return
        end
        if ready then
            Sets().ClearIgnoredSlotsForSave()
            for slot = 1, 19 do
                if not gear[slot] then Sets().IgnoreSlotForSave(slot) end
            end
            local id = SetId()
            if id then Sets().SaveEquipmentSet(id) else Sets().CreateEquipmentSet(SET_NAME, ICON) end
            Sets().ClearIgnoredSlotsForSave()
        else
            ns.Alert(L["Could not equip all fishing gear; the equipment set was not saved."])
        end
        for slot, link in pairs(previous) do Api.Equip(link, slot) end
    end
    Save(10)
end

local function Select()
    local id = SetId()
    if id then
        -- Rebuild sets that include the removed ammunition slot.
        local items = Sets().GetItemIDs(id)
        if items and items[18] and items[18] > 1 then
            if Api.InCombat() then return end
            Delete(id)
        else
            return
        end
    end
    Create()
end

-- What is worn now, for restoring when no earlier set matches.
local function Snapshot()
    local worn = {}
    for slot = 1, 19 do worn[slot] = Api.WornLink(slot) end
    return worn
end

local function Switch()
    if not Sets() then return nil end
    if Api.InCombat() then return nil, L["Gear cannot be changed during combat."] end
    local id = SetId()
    if not id then
        Create()
        return nil, L["Building the fishing equipment set; try again in a moment."]
    end
    local store = ns.Branch("char", "equipmentSet")
    if IsWorn(id) or Tackle.HasPole() then
        if store.previousSet and Sets().GetEquipmentSetInfo(store.previousSet) then
            Sets().UseEquipmentSet(store.previousSet)
        elseif store.previousGear then
            for slot, link in pairs(store.previousGear) do Api.Equip(link, slot) end
        else
            return nil, L["There is no earlier gear to restore."]
        end
        store.previousSet, store.previousGear = nil, nil
        return false
    end
    store.previousSet = nil
    for _, other in ipairs(Sets().GetEquipmentSetIDs()) do
        if other ~= id and IsWorn(other) then store.previousSet = other break end
    end
    store.previousGear = Snapshot()
    Sets().UseEquipmentSet(id)
    return true
end

ns.Switcher:Register({ key = "equipment", name = L["Game equipment sets"], priority = 3,
    available = function() return Sets() ~= nil end, select = Select, switch = Switch })

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
    and Enum.TooltipDataType.EquipmentSet then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.EquipmentSet, function(tooltip)
        local title = _G[(tooltip:GetName() or "") .. "TextLeft1"]
        local id = SetId()
        if not (id and title and title:GetText() == SET_NAME) then return end
        local skill, style = 0, 0
        for _, itemId in pairs(Sets().GetItemIDs(id) or {}) do
            if itemId > 1 then
                local _, link = Api.ItemInfo(itemId)
                local bonus = Tackle.Bonus(link)
                skill, style = skill + bonus, style + bonus + ns.Gear.ItemStyle(itemId)
            end
        end
        tooltip:AddLine(string.format(L["Fishing +%d, style %d"], skill, style), 0.42, 0.87, 0.76)
    end)
end
