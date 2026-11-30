-- The built-in gear manager: named sets per character, equipped from the bags.
-- The visual editor lives in UI/GearPage.lua.
local _, ns = ...
local L, Api, Tackle = ns.L, ns.Api, ns.Tackle

local Gear = {}
ns.Gear = Gear

Gear.MAX_SETS = 8

Gear.SLOTS = {
    "HeadSlot", "NeckSlot", "ShoulderSlot", "BackSlot", "ChestSlot", "ShirtSlot", "TabardSlot",
    "WristSlot", "HandsSlot", "WaistSlot", "LegsSlot", "FeetSlot", "Finger0Slot", "Finger1Slot",
    "Trinket0Slot", "Trinket1Slot", "MainHandSlot", "SecondaryHandSlot",
}

local ItemId = Api.ItemId
Gear.ItemId = ItemId

local function Store()
    local store = ns.Branch("char", "gear")
    store.sets, store.order = store.sets or {}, store.order or {}
    return store
end

local function SlotId(slot)
    return (GetInventorySlotInfo(slot))
end

-- What is worn in one slot, in the shape stored in a set.
local function Capture(slot)
    local id = SlotId(slot)
    local link = id and GetInventoryItemLink("player", id)
    if not link then return nil end
    return { link = link, texture = GetInventoryItemTexture and GetInventoryItemTexture("player", id) or nil }
end
Gear.Capture = Capture

-- Every item id currently in the bags, mapped to how many copies.
local function BagCounts()
    local counts = {}
    Api.EachBagItem(function(id) counts[id] = (counts[id] or 0) + 1 end)
    return counts
end

function Gear:List()
    local store = Store()
    local names = {}
    for _, name in ipairs(store.order) do
        if store.sets[name] then names[#names + 1] = name end
    end
    return names
end

function Gear:Get(name)
    return Store().sets[name]
end

function Gear:Active()
    local store = Store()
    if store.active and store.sets[store.active] then return store.active end
    return store.order[1]
end

function Gear:SetActive(name)
    local store = Store()
    if store.sets[name] then store.active = name end
end

function Gear:Create(name, fromWorn)
    name = name and string.match(name, "^%s*(.-)%s*$") or ""
    if name == "" then return nil, L["Give the set a name."] end
    local store = Store()
    if store.sets[name] then return nil, string.format(L["A set named %s already exists."], name) end
    if #store.order >= Gear.MAX_SETS then return nil, string.format(L["You can keep up to %d sets."], Gear.MAX_SETS) end
    store.sets[name] = { slots = {} }
    store.order[#store.order + 1] = name
    store.active = name
    if fromWorn then self:SaveWorn(name) end
    return name
end

function Gear:Delete(name)
    local store = Store()
    if not store.sets[name] then return false end
    store.sets[name] = nil
    for i, n in ipairs(store.order) do
        if n == name then table.remove(store.order, i) break end
    end
    if store.active == name then store.active = store.order[1] end
    return true
end

-- Replace the whole set with everything currently worn.
function Gear:SaveWorn(name)
    local set = Store().sets[name]
    if not set then return false end
    set.slots = {}
    for _, slot in ipairs(Gear.SLOTS) do
        set.slots[slot] = Capture(slot)
    end
    return true
end

-- Store (or clear, with info == nil) one slot.
function Gear:SetSlot(name, slot, info)
    local set = Store().sets[name]
    if not set then return false end
    set.slots[slot] = info
    return true
end

function Gear:Count(name)
    local n = 0
    local set = Store().sets[name]
    for _ in pairs(set and set.slots or {}) do n = n + 1 end
    return n
end

-- Per-slot state for a set: "worn", "bag" or "missing". Also returns totals.
function Gear:Status(name)
    local set = Store().sets[name]
    local states, totals = {}, { worn = 0, bag = 0, missing = 0, total = 0 }
    if not set then return states, totals end
    local bags = BagCounts()
    for slot, info in pairs(set.slots) do
        local id = ItemId(info.link)
        local worn = ItemId(GetInventoryItemLink("player", SlotId(slot)))
        local state
        if worn and worn == id then
            state = "worn"
        elseif id and (bags[id] or 0) > 0 then
            state = "bag"
        else
            state = "missing"
        end
        states[slot] = state
        totals[state] = totals[state] + 1
        totals.total = totals.total + 1
    end
    return states, totals
end

-- Themed items and their cosmetic score.
Gear.STYLE = { [19944] = 30, [33820] = 15, [7996] = 10, [19979] = 5, [19972] = 5, [6202] = 5,
    [19969] = 5, [19947] = 4, [6263] = 4, [3342] = 4, [792] = 4, [1560] = 4, [5310] = 4, [8749] = 3,
    [19039] = 3, [3889] = 3, [9508] = 3, [15405] = 3, [15406] = 3, [11152] = 2, [14584] = 2,
    [5107] = 2, [13402] = 2, [10658] = 2, [3287] = 2, [4048] = 1, [10250] = 1, [6795] = 1,
    [2576] = 1, [1678] = 1, [6179] = 1, [3567] = 1 }

function Gear.ItemStyle(id) return Gear.STYLE[id] or 0 end

-- Fishing skill and style points for everything stored in a set.
function Gear:Points(name)
    local set = Store().sets[name]
    local skill, style = 0, 0
    for _, info in pairs(set and set.slots or {}) do
        local bonus = Tackle.Bonus(info.link)
        skill = skill + bonus
        local id = ItemId(info.link)
        if id then style = style + bonus + Gear.ItemStyle(id) end
    end
    return skill, style
end

local function EquipInfo(info, slot)
    local id = SlotId(slot)
    if not (id and info and info.link) then return false end
    Api.Equip(info.link, id)
    return true
end

-- Put a set on. Returns the number of slots changed, or nil and a reason.
function Gear:Equip(name)
    local set = Store().sets[name]
    if not set then return nil, L["That set no longer exists."] end
    if Api.InCombat() then return nil, L["Gear cannot be changed during combat."] end
    local states = self:Status(name)
    local changed = 0
    for slot, info in pairs(set.slots) do
        if states[slot] == "bag" and EquipInfo(info, slot) then changed = changed + 1 end
    end
    Store().active = name
    return changed
end

-- Remember what is worn in the slots a set will replace, so the swap can be undone.
local function Snapshot(name)
    local set = Store().sets[name]
    local snapshot = {}
    for slot in pairs(set and set.slots or {}) do
        snapshot[slot] = Capture(slot)
    end
    -- A two-handed pole also removes whatever is in the off hand.
    if set and set.slots.MainHandSlot then
        snapshot.SecondaryHandSlot = Capture("SecondaryHandSlot")
    end
    return snapshot
end

local function Restore(snapshot)
    local changed = 0
    -- Slot order matters: the main hand must change before the off hand can be filled.
    for _, slot in ipairs(Gear.SLOTS) do
        local info = snapshot and snapshot[slot]
        if info and EquipInfo(info, slot) then changed = changed + 1 end
    end
    return changed
end

-- Is every stored item of this set currently on the character?
function Gear:IsWorn(name)
    local _, totals = self:Status(name)
    return totals.total > 0 and totals.worn == totals.total
end

-- Create or refresh a set from the best fishing gear carried and worn.
function Gear:Suggest(name)
    local slots = {}
    local names = {}
    for _, slot in ipairs(Gear.SLOTS) do names[SlotId(slot) or 0] = slot end
    local count = 0
    for slotId, item in pairs(Tackle.BestGear()) do
        local slot = names[slotId]
        if slot then
            local _, _, _, icon = Api.ItemInfo(item.link)
            slots[slot] = { link = item.link, texture = icon }
            count = count + 1
        end
    end
    if count == 0 then return nil, L["No fishing gear found."] end
    if not self:Get(name) then
        local created, reason = self:Create(name)
        if not created then return nil, reason end
    end
    Store().sets[name].slots = slots
    self:SetActive(name)
    return name
end

-- Fishing swap used by the command, key binding, minimap button and Outfits page.
-- Returns true when the fishing set is going on, false when the old gear comes back.
local function Switch()
    local name = Gear:Active()
    if not name or Gear:Count(name) == 0 then
        return nil, L["Save a gear set first on the Outfits page."]
    end
    if Api.InCombat() then return nil, L["Gear cannot be changed during combat."] end
    if CursorHasItem and CursorHasItem() then return nil, L["Put down the item on your cursor first."] end
    local store = Store()
    if Gear:IsWorn(name) then
        if not store.restore then return nil, L["That set is already worn."] end
        Restore(store.restore)
        store.restore = nil
        return false
    end
    local _, totals = Gear:Status(name)
    if totals.missing > 0 then
        return nil, string.format(L["%d item(s) of this set cannot be found."], totals.missing)
    end
    store.restore = Snapshot(name)
    Gear:Equip(name)
    return true
end
Gear.Switch = Switch

ns.Switcher:Register({ key = "sets", name = L["Reel Catchy gear"], priority = 1, switch = Switch })
