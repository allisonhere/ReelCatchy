-- Recognises fishing loot, loots it and hands each item to the catch database.
-- Messages: loot:fishing(items), loot:closed
local _, ns = ...
local L, Api = ns.L, ns.Api

local Loot = {}
ns.Loot = Loot

local CHANNEL_GRACE, CLICK_GRACE, REPEAT_GRACE = 3, 45, 3
local POOL_ACHIEVEMENT, POOL_WINDOW = 5036, 0.75

local processed, lastFishingLoot, poolAt, poolCount = false, nil, nil, nil

-- Being in fishing mode or holding a pole is deliberately not enough.
function Loot:IsFishing(now)
    if ns.Channel:Within(CHANNEL_GRACE) then return true end
    local easy = ns.EasyCast
    if easy.firstLootPending and easy.clickedAt and now - easy.clickedAt <= CLICK_GRACE then return true end
    return lastFishingLoot ~= nil and now - lastFishingLoot <= REPEAT_GRACE
end

local function GameAutoLoots()
    if not GetCVarBool then return false end
    local toggled = IsModifiedClick and IsModifiedClick("AUTOLOOTTOGGLE")
    return GetCVarBool("autoLootDefault") ~= (toggled and true or false)
end

function Loot:Read()
    local items = {}
    for slot = 1, (GetNumLootItems and GetNumLootItems() or 0) do
        local link = GetLootSlotLink(slot)
        local id = Api.ItemId(link)
        if id then
            local icon, name, quantity, _, quality = GetLootSlotInfo(slot)
            items[#items + 1] = { id = id, name = name or string.match(link, "%[(.-)%]"),
                quantity = math.max(1, quantity or 1), quality = quality, icon = icon }
        end
    end
    return items
end

local openingAt -- a caught quest fish was just opened
local fishingWindow = false -- the open loot window holds a catch
local OPEN_WINDOW = 3

local function LootAll()
    if Api.AddOnEnabled("FishWarden") then return end
    for slot = GetNumLootItems(), 1, -1 do LootSlot(slot) end
end

ns.Listen("click", function(action) if action.open then openingAt = GetTime() end end)

function Loot:Open()
    if processed then return end
    local now = GetTime()
    -- The contents of an opened fish are looted but are not a fishing catch.
    if openingAt and now - openingAt <= OPEN_WINDOW then
        openingAt, processed = nil, true
        LootAll()
        return
    end
    if not self:IsFishing(now) then return end
    processed, fishingWindow, lastFishingLoot = true, true, now
    ns.EasyCast.firstLootPending = false
    local items = self:Read()
    local pool = poolAt ~= nil and now - poolAt <= POOL_WINDOW

    ns.Emit("loot:fishing", items)
    for _, item in ipairs(items) do
        item.pool = pool
        ns.Catches:Record(item)
    end
    if GameAutoLoots() or ns.Get("AutoLoot") then LootAll() end
end

function Loot:Close()
    if processed and fishingWindow then lastFishingLoot = GetTime() end
    processed, fishingWindow = false, false
    ns.Emit("loot:closed")
end

ns.On("LOOT_READY", function() Loot:Open() end)
ns.On("LOOT_OPENED", function() Loot:Open() end)
ns.On("LOOT_CLOSED", function() Loot:Close() end)

-- Pool catches advance a criterion of the pool-fishing achievement where it exists.
local function PoolProgress()
    if not (GetAchievementCriteriaInfo and GetAchievementNumCriteria) then return end
    local ok, total = pcall(function()
        local sum = 0
        for i = 1, GetAchievementNumCriteria(POOL_ACHIEVEMENT) do
            sum = sum + (select(4, GetAchievementCriteriaInfo(POOL_ACHIEVEMENT, i)) or 0)
        end
        return sum
    end)
    if ok then return total end
end

ns.On("CRITERIA_UPDATE", function()
    local count = PoolProgress()
    if poolCount and count and count > poolCount then poolAt = GetTime() end
    poolCount = count
end)
ns.Listen("world", function() poolCount = PoolProgress() end)

ns.Option({ key = "AutoLoot", default = true, page = "casting", kind = "toggle",
    label = L["Loot fishing catches automatically"] })
