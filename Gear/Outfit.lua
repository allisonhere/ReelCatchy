-- The outfit editor's logic: one saved fishing outfit per character, swapped one item at
-- a time so that bag locks and bag types are respected.
--   char.outfit = { slots = { [slotId] = { link, use } }, previous = { [slotId] = link|false },
--                   origin = { [itemString] = bag } }
local _, ns = ...
local L, Api, Tackle = ns.L, ns.Api, ns.Tackle

local Outfit = {}
ns.Outfit = Outfit

local MAIN, OFF, TABARD_SLOT = 16, 17, 19
local TEMP_POLE, TABARD = 118381, 89401
local STEP, RETRIES = 0.15, 30

local Container = C_Container or {}

local function Store()
    local store = ns.Branch("char", "outfit")
    store.slots, store.origin = store.slots or {}, store.origin or {}
    return store
end
Outfit.Store = Store

local function ItemString(link) return link and (string.match(link, "item:[%-%d:]+") or link) end

function Outfit.IsTwoHanded(link)
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not (link and instant) then return false end
    return select(4, instant(link)) == "INVTYPE_2HWEAPON"
end

function Outfit.Fits(link, slot)
    for _, other in ipairs(Tackle.SlotsFor(link) or {}) do
        if other == slot then return true end
    end
    return false
end

---------------------------------------------------------------- editing
function Outfit:Get(slot) return Store().slots[slot] end

function Outfit:Set(slot, link)
    if not Outfit.Fits(link, slot) then return false, L["That item does not go in this slot."] end
    local slots = Store().slots
    if slot == OFF and slots[MAIN] and Outfit.IsTwoHanded(slots[MAIN].link) then
        return false, L["A two-handed weapon leaves the off hand empty."]
    end
    slots[slot] = { link = link, use = true }
    if slot == MAIN and Outfit.IsTwoHanded(link) then slots[OFF] = nil end
    ns.Emit("outfit")
    return true
end

function Outfit:Clear(slot)
    Store().slots[slot] = nil
    ns.Emit("outfit")
end

function Outfit:SetUse(slot, use)
    local entry = Store().slots[slot]
    if entry then
        entry.use = use and true or false
        ns.Emit("outfit")
    end
end

function Outfit:IsEmpty() return next(Store().slots) == nil end

-- Fill the outfit with the best fishing gear carried (lure hats and the temporary pole
-- are left out).
function Outfit:Suggest()
    local slots = {}
    for slot, item in pairs(Tackle.BestGear()) do slots[slot] = { link = item.link, use = true } end
    if slots[MAIN] and Outfit.IsTwoHanded(slots[MAIN].link) then slots[OFF] = nil end
    Store().slots = slots
    ns.Emit("outfit")
    return next(slots) ~= nil
end

-- Total fishing bonus and style points of the slots in use.
function Outfit:Points()
    local skill, style = 0, 0
    for _, entry in pairs(Store().slots) do
        if entry.use then
            local s = Outfit.ItemPoints(entry.link)
            skill, style = skill + Tackle.Bonus(entry.link), style + s
        end
    end
    return skill, style
end

function Outfit.ItemPoints(link)
    local id = Api.ItemId(link)
    return Tackle.Bonus(link) + (id and ns.Gear.ItemStyle(id) or 0)
end

---------------------------------------------------------------- finding items
-- Returns { worn = slot } or { bag, slot }, preferring an exact match over the same item ID.
local function Locate(link)
    local wanted, id = ItemString(link), Api.ItemId(link)
    local loose
    for slot = 1, 19 do
        local worn = Api.WornLink(slot)
        if worn then
            if ItemString(worn) == wanted then return { worn = slot } end
            if Api.ItemId(worn) == id then loose = loose or { worn = slot } end
        end
    end
    local exact
    Api.EachBagItem(function(other, otherLink, bag, slot)
        if ItemString(otherLink) == wanted then
            exact = { bag = bag, slot = slot }
            return true
        end
        if other == id then loose = loose or { bag = bag, slot = slot } end
    end)
    return exact or loose
end
Outfit.Locate = Locate

local function Poles()
    local list = {}
    local worn = Api.WornLink(MAIN)
    if worn and Tackle.IsPole(worn) then list[1] = worn end
    Api.EachBagItem(function(_, link)
        if Tackle.IsPole(link) then list[#list + 1] = link end
    end)
    return list
end

-- The items a swap should put on. "pick" chooses the random pole.
function Outfit:Target(pick)
    local targets = {}
    for slot, entry in pairs(Store().slots) do
        if entry.use then targets[slot] = entry.link end
    end
    local temporary = Locate("item:" .. TEMP_POLE)
    if temporary and Api.ItemId(temporary.worn and Api.WornLink(temporary.worn)
        or Api.BagLink(temporary.bag, temporary.slot)) == TEMP_POLE then
        targets[MAIN] = temporary.worn and Api.WornLink(temporary.worn)
            or Api.BagLink(temporary.bag, temporary.slot)
    elseif ns.Get("OutfitAnyPole") then
        local poles = Poles()
        if #poles > 0 then targets[MAIN] = poles[(pick or math.random)(#poles)] end
    end
    if ns.Get("OutfitTabard") and (Api.ItemCount(TABARD) > 0 or Api.WornId(TABARD_SLOT) == TABARD) then
        local where = Locate("item:" .. TABARD)
        if where then
            targets[TABARD_SLOT] = where.worn and Api.WornLink(where.worn) or Api.BagLink(where.bag, where.slot)
        end
    end
    if targets[MAIN] and Outfit.IsTwoHanded(targets[MAIN]) then targets[OFF] = nil end
    return targets
end

local function Wearing(slot, link)
    local worn = Api.WornLink(slot)
    if link == false then return worn == nil end
    return worn ~= nil and Api.ItemId(worn) == Api.ItemId(link)
end

local function IsWorn(targets)
    for slot, link in pairs(targets) do
        local anyPole = slot == MAIN and ns.Get("OutfitAnyPole") and Tackle.IsPole(Api.WornLink(MAIN))
        if not (anyPole or Wearing(slot, link)) then return false end
    end
    return true
end

---------------------------------------------------------------- planning
-- Ordered moves { slot, link|false } needed to reach the targets.
local function Plan(targets)
    local moves = {}
    local main = targets[MAIN]
    if main and Outfit.IsTwoHanded(main) and Api.WornLink(OFF) then
        moves[#moves + 1] = { slot = OFF, link = false }
    end
    for slot = 1, 19 do
        local link = targets[slot]
        local displaced = slot == OFF and main and Outfit.IsTwoHanded(main)
        if link ~= nil and not displaced and not Wearing(slot, link) then
            moves[#moves + 1] = { slot = slot, link = link }
        end
    end
    return moves
end

-- Bag family compatibility: family 0 takes anything.
local function Fits(bag, link)
    if not Container.GetContainerNumFreeSlots then return true end
    local _, family = Container.GetContainerNumFreeSlots(bag)
    if not family or family == 0 then return true end
    local itemFamily = C_Item and C_Item.GetItemFamily and C_Item.GetItemFamily(link) or 0
    return bit ~= nil and bit.band(family, itemFamily) ~= 0
end

local function EmptySlot(bag)
    for slot = 1, Api.BagSlots(bag) do
        if not Api.BagLink(bag, slot) then return slot end
    end
end

local function FreeSlot(link, preferred)
    local order = {}
    if preferred then order[1] = preferred end
    for bag = 0, (NUM_BAG_SLOTS or 4) do order[#order + 1] = bag end
    for _, bag in ipairs(order) do
        local slot = Fits(bag, link) and EmptySlot(bag)
        if slot then return bag, slot end
    end
end

local function GeneralSpace()
    local free = 0
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local family = 0
        if Container.GetContainerNumFreeSlots then family = select(2, Container.GetContainerNumFreeSlots(bag)) or 0 end
        if family == 0 then
            for slot = 1, Api.BagSlots(bag) do
                if not Api.BagLink(bag, slot) then free = free + 1 end
            end
        end
    end
    return free
end

---------------------------------------------------------------- the swap
local busy -- the running swap

function Outfit:IsBusy() return busy ~= nil end

-- The targets of the next switch, and whether it restores the previous gear.
local function Next(pick)
    local previous = Store().previous
    if previous and next(previous) then return previous, true end
    return Outfit:Target(pick), false
end

-- Can a switch succeed now? Returns true, or false and the reason.
function Outfit:Check()
    if Api.InCombat() then return false, L["Gear cannot be changed during combat."] end
    if busy then return false, L["A gear swap is already running."] end
    if CursorHasItem and CursorHasItem() then return false, L["Put down the item on your cursor first."] end
    local targets, restoring = Next(function() return 1 end)
    if not next(targets) then return false, L["The outfit is empty."] end
    local moves = Plan(targets)
    if #moves == 0 then
        if restoring then return true end
        return false, L["The outfit is already worn."]
    end
    if not restoring and IsWorn(targets) then return false, L["The outfit is already worn."] end
    local needed, missing = 0, 0
    for _, move in ipairs(moves) do
        if move.link == false then
            if Api.WornLink(move.slot) then needed = needed + 1 end
        elseif not Locate(move.link) then
            missing = missing + 1
        end
    end
    -- Items to restore that have gone are skipped rather than blocking the rest.
    if missing > 0 and not restoring then
        return false, string.format(L["%d item(s) of this set cannot be found."], missing)
    end
    if needed > GeneralSpace() then return false, L["Not enough free bag space."] end
    return true
end

local function Locked(where)
    if where.worn then return IsInventoryItemLocked and IsInventoryItemLocked(where.worn) end
    local info = Container.GetContainerItemInfo and Container.GetContainerItemInfo(where.bag, where.slot)
    return info and info.isLocked
end

local function Finish(reason)
    local swap = busy
    busy = nil
    if not swap then return end
    if reason then
        if ClearCursor then ClearCursor() end
        ns.Alert(reason)
    elseif swap.restoring then
        Store().previous = nil
    end
    ns.Emit("outfit")
end

-- Perform one move; returns "done", "wait" or a failure reason.
local function Perform(move)
    if Wearing(move.slot, move.link) then return "done" end
    if CursorHasItem and CursorHasItem() then return "wait" end
    local store = Store()
    if move.link == false then
        if Locked({ worn = move.slot }) then return "wait" end
        local link = Api.WornLink(move.slot)
        local bag, slot = FreeSlot(link, store.origin[ItemString(link)])
        if not bag then return L["Not enough free bag space."] end
        PickupInventoryItem(move.slot)
        Container.PickupContainerItem(bag, slot)
    else
        local from = Locate(move.link)
        if not from then
            return busy.restoring and "done" or L["An outfit item has gone missing."]
        end
        if Locked(from) or Locked({ worn = move.slot }) then return "wait" end
        if from.worn then
            PickupInventoryItem(from.worn)
        else
            if not busy.restoring then store.origin[ItemString(move.link)] = from.bag end
            Container.PickupContainerItem(from.bag, from.slot)
        end
        PickupInventoryItem(move.slot)
        -- If the displaced item stayed on the cursor, put it where the new one came from.
        if CursorHasItem and CursorHasItem() then
            if from.worn then PickupInventoryItem(from.worn)
            else Container.PickupContainerItem(from.bag, from.slot) end
        end
    end
    return "wait" -- confirmed on a later step
end

local function Step()
    if not busy then return end
    if Api.InCombat() then return Finish(L["Gear swap stopped by combat."]) end
    local move = busy.moves[1]
    if not move then return Finish() end
    local result = Perform(move)
    if result == "done" then
        table.remove(busy.moves, 1)
        busy.tries = 0
    elseif result == "wait" then
        busy.tries = busy.tries + 1
        if busy.tries > RETRIES then return Finish(L["Gear swap stopped: an item would not move."]) end
    else
        return Finish(result)
    end
    local token = busy
    C_Timer.After(STEP, function() if busy == token then Step() end end)
end

-- true when the outfit is going on, false when old gear is coming back, nil and a reason.
function Outfit:Switch()
    local ok, reason = self:Check()
    if not ok then return nil, reason end
    local targets, restoring = Next()
    local moves = Plan(targets)
    if not restoring then
        local previous = {}
        for _, move in ipairs(moves) do previous[move.slot] = Api.WornLink(move.slot) or false end
        if targets[MAIN] and Outfit.IsTwoHanded(targets[MAIN]) then
            previous[OFF] = Api.WornLink(OFF) or nil
        end
        Store().previous = previous
    end
    busy = { moves = moves, restoring = restoring, tries = 0 }
    Step()
    return not restoring
end

ns.On("UI_ERROR_MESSAGE", function(_, message)
    if busy and message and Api.Readable(message)
        and (message == ERR_INV_FULL or message == ERR_ITEM_NOT_FOUND) then
        Finish(message)
    end
end)

---------------------------------------------------------------- weapons in combat
local combatSwapped

ns.On("PLAYER_REGEN_DISABLED", function()
    if busy then Finish(L["Gear swap stopped by combat."]) end
    if not (ns.char and ns.Get("OutfitCombat") and Tackle.HasPole()) then return end
    local previous = Store().previous
    if not (previous and previous[MAIN]) then return end
    combatSwapped = Api.WornLink(MAIN)
    pcall(Api.Equip, previous[MAIN], MAIN)
    if previous[OFF] then pcall(Api.Equip, previous[OFF], OFF) end
end)

ns.On("PLAYER_REGEN_ENABLED", function()
    if combatSwapped then
        local pole = combatSwapped
        combatSwapped = nil
        C_Timer.After(0.2, function() if not Api.InCombat() then Api.Equip(pole, MAIN) end end)
    end
end)

ns.Switcher:Register({ key = "outfit", name = L["Outfit editor"], priority = 2,
    available = function() return ns.Get("UseOutfit") end,
    switch = function() return Outfit:Switch() end })

local function Changed() ns.Emit("outfit") end
ns.Option({ key = "UseOutfit", default = true, page = "outfit", kind = "toggle",
    label = L["Use the outfit editor for swapping"], onChange = Changed })
ns.Option({ key = "OutfitAnyPole", default = true, page = "outfit", kind = "toggle", parent = "UseOutfit",
    label = L["Use any fishing pole"], onChange = Changed,
    tooltip = L["Pick one of your poles at random. A temporary pole always takes priority."] })
ns.Option({ key = "OutfitTabard", default = true, page = "outfit", kind = "toggle", parent = "UseOutfit",
    label = L["Include the fishing tabard"], onChange = Changed })
ns.Option({ key = "OutfitCombat", default = false, page = "outfit", kind = "toggle", parent = "UseOutfit",
    label = L["Swap weapons back during combat"],
    tooltip = L["Your weapons return when a fight starts and the pole afterwards. The game may refuse this."] })
