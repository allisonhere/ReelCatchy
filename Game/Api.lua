-- Thin wrappers over client APIs, so that client differences live in one place.
local _, ns = ...

local Api = {}
ns.Api = Api

Api.MAINHAND, Api.OFFHAND, Api.FISHING_TOOL = 16, 17, 28

-- Some combat-restricted values cannot be inspected by addons.
function Api.Readable(value)
    return not (issecretvalue and issecretvalue(value))
end

function Api.InCombat()
    return (InCombatLockdown and InCombatLockdown()) and true or false
end

---------------------------------------------------------------- items
local Item = C_Item or {}
local Container = C_Container or {}

function Api.ItemId(link)
    if type(link) == "number" then return link end
    return link and tonumber(string.match(link, "item:(%d+)"))
end

-- name, link, quality, icon, classID, subclassID; fields are nil until the client has the data.
function Api.ItemInfo(item)
    local get = Item.GetItemInfo or GetItemInfo
    local name, link, quality, icon, classID, subclassID
    if get then
        local r = { get(item) }
        name, link, quality, icon, classID, subclassID = r[1], r[2], r[3], r[10], r[12], r[13]
    end
    local instant = Item.GetItemInfoInstant or GetItemInfoInstant
    if instant and item then
        local _, _, _, _, instantIcon, instantClass, instantSub = instant(item)
        icon, classID, subclassID = icon or instantIcon, classID or instantClass, subclassID or instantSub
    end
    return name, link, quality, icon, classID, subclassID
end

function Api.ItemName(id)
    return (Api.ItemInfo(id))
end

function Api.ItemIcon(id)
    local _, _, _, icon = Api.ItemInfo(id)
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function Api.ItemSpell(id)
    local get = Item.GetItemSpell or GetItemSpell
    if not get then return end
    local _, spellId = get(id)
    return spellId
end

function Api.ItemCount(id)
    local get = Item.GetItemCount or GetItemCount
    return get and get(id) or 0
end

function Api.ItemCooldown(id)
    local get = Container.GetItemCooldown or GetItemCooldown
    if not get then return 0 end
    local start, duration = get(id)
    if not (Api.Readable(start) and Api.Readable(duration)) then return 0 end
    if not start or start == 0 or not duration then return 0 end
    return math.max(0, start + duration - GetTime())
end

function Api.HasToy(id)
    return PlayerHasToy and PlayerHasToy(id) and true or false
end

function Api.ToyUsable(id)
    if not Api.HasToy(id) then return false end
    if C_ToyBox and C_ToyBox.IsToyUsable then return C_ToyBox.IsToyUsable(id) ~= false end
    return true
end

---------------------------------------------------------------- bags and equipment
function Api.BagSlots(bag)
    local get = Container.GetContainerNumSlots or GetContainerNumSlots
    return get and get(bag) or 0
end

function Api.BagLink(bag, slot)
    local get = Container.GetContainerItemLink or GetContainerItemLink
    return get and get(bag, slot)
end

-- Calls fn(itemId, link, bag, slot) for every occupied bag slot until fn returns true.
function Api.EachBagItem(fn)
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, Api.BagSlots(bag) do
            local link = Api.BagLink(bag, slot)
            local id = Api.ItemId(link)
            if id and fn(id, link, bag, slot) then return id, bag, slot end
        end
    end
end

function Api.FindInBags(id)
    local found, bag, slot = Api.EachBagItem(function(other) return other == id end)
    if found then return bag, slot end
end

function Api.WornLink(slot)
    return GetInventoryItemLink and GetInventoryItemLink("player", slot)
end

function Api.WornId(slot)
    return Api.ItemId(Api.WornLink(slot))
end

function Api.Equip(link, slot)
    local equip = Item.EquipItemByName or EquipItemByName
    if equip then equip(link, slot) end
end

---------------------------------------------------------------- spells and auras
function Api.SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id))
end

function Api.KnowsSpell(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(id) end
    return IsPlayerSpell and IsPlayerSpell(id)
end

-- The player's aura with this spell ID, or nil. Never errors on restricted data.
function Api.Buff(spellId)
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellId)
    if ok and aura and Api.Readable(aura) then return aura end
end

function Api.HasBuff(spellId)
    return spellId ~= nil and Api.Buff(spellId) ~= nil
end

function Api.CancelBuff(spellId)
    if Api.InCombat() then return end
    if C_Spell and C_Spell.CancelSpellByID then
        C_Spell.CancelSpellByID(spellId)
    elseif CancelSpellByID then
        CancelSpellByID(spellId)
    end
end

-- name, startSeconds, endSeconds, spellID of the player's channel.
function Api.Channel()
    if not UnitChannelInfo then return nil end
    local name, _, _, startMs, endMs, _, _, spellId = UnitChannelInfo("player")
    if not (Api.Readable(name) and Api.Readable(spellId)) or not name then return nil end
    if not (Api.Readable(startMs) and Api.Readable(endMs)) then return name, nil, nil, spellId end
    return name, startMs / 1000, endMs / 1000, spellId
end

function Api.IsCasting()
    if not UnitCastingInfo then return false end
    local name = UnitCastingInfo("player")
    return Api.Readable(name) and name ~= nil
end

---------------------------------------------------------------- addons and settings
function Api.AddOnEnabled(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(name) and true or false end
    return IsAddOnLoaded and IsAddOnLoaded(name) and true or false
end

function Api.GetCVar(name)
    if C_CVar and C_CVar.GetCVar then return C_CVar.GetCVar(name) end
    return GetCVar and GetCVar(name)
end

function Api.SetCVar(name, value)
    local set = (C_CVar and C_CVar.SetCVar) or SetCVar
    if set then pcall(set, name, value) end
end

function Api.PlaySound(kit)
    if PlaySound and kit then PlaySound(kit, "Master") end
end

---------------------------------------------------------------- minimap tracking
-- index, active for the tracking entry of a spell.
function Api.Tracking(spellId)
    local M = C_Minimap
    if not (M and M.GetNumTrackingTypes and M.GetTrackingInfo) then return end
    local name = Api.SpellName(spellId)
    for index = 1, M.GetNumTrackingTypes() do
        local info = M.GetTrackingInfo(index)
        if info and (info.spellID == spellId or (name and info.name == name)) then
            return index, info.active and true or false
        end
    end
end

function Api.SetTracking(index, on)
    if C_Minimap and C_Minimap.SetTracking then C_Minimap.SetTracking(index, on) end
end

---------------------------------------------------------------- tooltips
-- Left-hand text of every tooltip line for an item link.
function Api.TooltipLines(link)
    local lines = {}
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink and link then
        local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
        if ok and data and data.lines then
            for _, line in ipairs(data.lines) do
                if line.leftText and Api.Readable(line.leftText) then lines[#lines + 1] = line.leftText end
            end
        end
    end
    return lines
end
