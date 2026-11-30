-- Fishing pools: recognition, stored positions and per-subzone pool catches.
--   account.pools[mapId] = list of { kind, x, y, sub, catches, fish = {[id]=n}, first, seen, caught }
--   account.poolCatches[mapId][subKey][itemId] = count
local _, ns = ...
local L, Api, World = ns.L, ns.Api, ns.World

local Pools = {}
ns.Pools = Pools

local MERGE_YARDS = 15
local KEEP_DAYS = 45
local MAX_PER_MAP = 1000

-- Pools that are not called "... School" are named after what they yield.
local NAMED_BY_ITEM = { 13422, 74857, 74864, 168016 }
local SCHOOL_ITEMS = { 6359, 6358, 21153, 21071, 6522, 74856, 74859, 74860, 74861, 74863, 74865,
    74852, 52325, 83064 }
for id = 41800, 41814 do SCHOOL_ITEMS[#SCHOOL_ITEMS + 1] = id end
for id = 53063, 53072 do SCHOOL_ITEMS[#SCHOOL_ITEMS + 1] = id end

function Pools:IsPoolName(name)
    if not name or name == "" then return false end
    if string.find(string.lower(name), string.lower(L["School"]), 1, true) then return true end
    for _, list in ipairs({ NAMED_BY_ITEM, SCHOOL_ITEMS }) do
        for _, id in ipairs(list) do
            local item = Api.ItemName(id)
            if item and string.find(name, item, 1, true) then return true end
        end
    end
    return false
end

local function Root() return ns.Branch("account", "pools") end

function Pools:List(mapId) return Root()[mapId] or {} end

local function Distance(mapId, x1, y1, x2, y2)
    local width, height = World.MapSize(mapId)
    if not width then width, height = 1000, 1000 end
    local dx, dy = (x1 - x2) * width, (y1 - y2) * height
    return math.sqrt(dx * dx + dy * dy)
end

-- Record one catch from a pool of this kind at a map position. Returns the pool and
-- whether it was newly discovered.
function Pools:Add(mapId, kind, x, y, subKey, itemId, quantity)
    local root = Root()
    root[mapId] = root[mapId] or {}
    local list, found, nearest = root[mapId], nil, MERGE_YARDS
    for _, pool in ipairs(list) do
        local d = Distance(mapId, x, y, pool.x, pool.y)
        if d <= nearest then found, nearest = pool, d end
    end
    local now, new = time(), false
    if not found then
        found = { x = x, y = y, catches = 0, sightings = 0, fish = {}, first = now }
        list[#list + 1] = found
        new = true
    end
    found.kind, found.sub = kind or found.kind, subKey or found.sub
    found.seen, found.sightings = now, (found.sightings or 0) + 1
    if itemId then
        found.catches = found.catches + 1
        found.fish[itemId] = (found.fish[itemId] or 0) + (quantity or 1)
        found.caught = now
    end
    return found, new
end

-- Drop stale pools and cap each map, oldest first.
function Pools:Maintain()
    local cutoff = time() - KEEP_DAYS * 86400
    for mapId, list in pairs(Root()) do
        local kept = {}
        for _, pool in ipairs(list) do
            if (pool.seen or 0) >= cutoff then kept[#kept + 1] = pool end
        end
        table.sort(kept, function(a, b) return a.seen > b.seen end)
        for i = #kept, MAX_PER_MAP + 1, -1 do kept[i] = nil end
        Root()[mapId] = kept
    end
end

function Pools:SubzoneCounts(mapId, subKey)
    local map = ns.Branch("account", "poolCatches")[mapId]
    return map and map[subKey] or {}
end

function Pools:Clear(mapId)
    Root()[mapId] = nil
    ns.Emit("pools:changed")
end

-- The name of the pool under the last bobber tooltip, if it was one.
local remembered
function Pools:Remember(name)
    if name == ns.Channel.BobberName() then return end -- keep the pool seen before the bobber
    remembered = self:IsPoolName(name) and name or nil
end
function Pools:Remembered() return remembered end

ns.Listen("catch", function(record)
    if not (record.pool or remembered) or record.missed then return end
    local byMap = ns.Branch("account", "poolCatches")
    byMap[record.mapId] = byMap[record.mapId] or {}
    local counts = byMap[record.mapId][record.subKey] or {}
    byMap[record.mapId][record.subKey] = counts
    counts[record.id] = (counts[record.id] or 0) + record.quantity

    local x, y = World.BobberPosition(record.mapId)
    if x then
        local pool, new = Pools:Add(record.mapId, remembered, x, y, record.subKey, record.id, record.quantity)
        if new and ns.Get("AnnouncePools") then
            ns.Print(L["New fishing pool recorded: %s."], pool.kind or L["unknown"])
        end
        ns.Emit("pools:changed")
    end
end)

ns.Listen("loot:closed", function() remembered = nil end)
ns.Listen("catches:reset", function()
    ns.account.pools, ns.account.poolCatches = {}, {}
    ns.Emit("pools:changed")
end)
ns.Listen("world", function() Pools:Maintain() end)

ns.Option({ key = "AnnouncePools", default = true, page = "general", kind = "toggle",
    label = L["Announce newly found pools"] })
ns.Option({ key = "PoolPins", default = true, page = "general", kind = "toggle",
    label = L["Show pools on the world map"], onChange = function() ns.Emit("pools:changed") end })
ns.Option({ key = "PoolFreshOnly", default = false, page = "general", kind = "toggle", parent = "PoolPins",
    label = L["Only pools seen in the last 10 minutes"], onChange = function() ns.Emit("pools:changed") end })
ns.Option({ key = "PoolShowAge", default = true, page = "general", kind = "toggle", parent = "PoolPins",
    label = L["Show when a pool was last seen"] })
ns.Option({ key = "PoolRadar", default = true, page = "general", kind = "toggle",
    label = L["Show nearby pools on the minimap"], onChange = function() ns.Emit("pools:changed") end })

ns.AddCommand("pools", "pools [fresh|clear]", L["toggle or clear world map pools"], function(args)
    if args == "" then
        ns.Set("PoolPins", not ns.Get("PoolPins"))
        ns.Print(ns.Get("PoolPins") and L["Pool pins shown."] or L["Pool pins hidden."])
    elseif args == "fresh" then
        ns.Set("PoolFreshOnly", not ns.Get("PoolFreshOnly"))
        ns.Print(ns.Get("PoolFreshOnly") and L["Showing fresh pools only."] or L["Showing all pools."])
    elseif args == "clear" then
        Pools:Clear(ns.World.MapId() or 0)
        ns.Print(L["Pools cleared for this map."])
    else
        return false
    end
end)

ns.AddCommand("radar", "radar", L["toggle minimap pools"], function()
    ns.Set("PoolRadar", not ns.Get("PoolRadar"))
    ns.Print(ns.Get("PoolRadar") and L["Minimap pools shown."] or L["Minimap pools hidden."])
end)
