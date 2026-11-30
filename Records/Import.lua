-- One-time import of the previous version's saved data. The layout was taken from saved
-- variable files written by the game. The old tables are only read.
local _, ns = ...
local L = ns.L

local Import = {}
ns.Import = Import

local MAX_SESSIONS = 30

local function Table(value) return type(value) == "table" and value or {} end
local function Number(value) return type(value) == "number" and value or 0 end

local function Counts(source)
    local copy = {}
    for id, count in pairs(Table(source)) do
        if type(id) == "number" and type(count) == "number" then copy[id] = count end
    end
    return copy
end

local function Add(into, from)
    for id, count in pairs(from) do into[id] = (into[id] or 0) + count end
end

---------------------------------------------------------------- account: catches and pools
local function Items(old)
    local items = ns.Catches.Root().items
    for id, fish in pairs(Table(old.Fishies)) do
        if type(id) == "number" and type(fish) == "table" then
            local item = items[id] or { names = {} }
            for key, value in pairs(fish) do
                if type(key) == "string" and key:match("^%l%l%u%u$") then
                    item.names[key] = item.names[key] or value
                end
            end
            item.icon = item.icon or fish.texture
            item.quality = item.quality or fish.quality
            local color = item.quality and item.quality ~= 1 and ITEM_QUALITY_COLORS
                and ITEM_QUALITY_COLORS[item.quality]
            item.color = color and { color.r, color.g, color.b } or item.color
            item.quest = item.quest or fish.quest == true or ns.Catches.QUEST[id] or nil
            item.openable = item.openable or fish.canopen == true or ns.Catches.OPENABLE[id] or nil
            items[id] = item
        end
    end
end

-- Subzones are numbered mapId * 1000 + index, with names in a parallel table.
local function Places(old)
    local maps = ns.Catches.Root().maps
    local names, skills, count = Table(old.SubZones), Table(old.FishingSkill), 0
    for index, fish in pairs(Table(old.FishingHoles)) do
        local mapId = type(index) == "number" and math.floor(index / 1000)
        if mapId and type(fish) == "table" then
            local name = type(names[index]) == "string" and names[index] or ns.World.MapName(mapId)
            local map = maps[mapId] or { total = 0, items = {}, subs = {} }
            maps[mapId] = map
            local sub = map.subs[name] or { total = 0, items = {}, names = {} }
            map.subs[name] = sub
            sub.names.enUS = sub.names.enUS or name
            for id, number in pairs(Counts(fish)) do
                local counted = ns.Catches:IsCounted(id) and number or 0
                Add(map.items, { [id] = number })
                Add(sub.items, { [id] = number })
                map.total = map.total + counted
                sub.total = sub.total + counted
                count = count + number
            end
            local skill = Number(skills[index])
            if skill > 0 then
                sub.skill = math.min(sub.skill or skill, skill)
                map.skill = math.min(map.skill or skill, skill)
            end
        end
    end
    return count
end

local function PoolData(old)
    local pools = ns.Branch("account", "pools")
    local pooled = ns.Branch("account", "poolCatches")
    local names = Table(old.SubZones)
    for mapId, list in pairs(Table(old.FishSchools)) do
        for _, pool in ipairs(Table(list)) do
            if type(pool) == "table" and pool.x and pool.y then
                local sub = names[pool.sidx]
                sub = type(sub) == "string" and sub or nil
                local fish = Counts(pool.fish)
                pools[mapId] = pools[mapId] or {}
                table.insert(pools[mapId], { x = pool.x, y = pool.y, sub = sub,
                    catches = Number(pool.count), sightings = Number(pool.count), fish = fish,
                    first = pool.firstSeen, seen = pool.lastSeen or pool.firstSeen, caught = pool.lastFish })
                if sub then
                    pooled[mapId] = pooled[mapId] or {}
                    pooled[mapId][sub] = pooled[mapId][sub] or {}
                    Add(pooled[mapId][sub], fish)
                end
            end
        end
    end
end

local function Spots(old)
    local spots = ns.CatchMap.Root()
    for mapId, cells in pairs(Table(old.CatchSpots)) do
        spots[mapId] = spots[mapId] or {}
        for key, cell in pairs(Table(cells)) do
            if not spots[mapId][key] and type(cell) == "table" and cell.x and cell.y then
                spots[mapId][key] = { x = cell.x, y = cell.y, n = Number(cell.n), first = cell.first,
                    last = cell.last, fish = Counts(cell.fish) }
            end
        end
    end
end

function Import.Account(old)
    Items(old) -- first: quest flags decide what counts towards totals
    local count = Places(old)
    PoolData(old)
    Spots(old)
    local hidden = ns.Branch("account", "hidden")
    for id, value in pairs(Table(old.HiddenFishies)) do
        if value then hidden[id] = true end
    end
    return count
end

---------------------------------------------------------------- character
local function Bucket(old)
    local zones = {}
    for mapId, zone in pairs(Table(old.zones)) do
        zones[mapId] = { casts = Number(zone.casts), catches = Number(zone.catches) }
    end
    return { casts = Number(old.casts), catches = Number(old.catches), misses = Number(old.misses),
        gold = Number(old.gold), interrupted = Number(old.interrupted), unlooted = Number(old.unresolved),
        biteSum = Number(old.hookTotal), biteCount = Number(old.hookCount),
        gapSum = Number(old.intervalTotal), gapCount = Number(old.intervalCount),
        items = Counts(old.perFish), zones = zones }
end

local function Session(old)
    local session = Bucket(old)
    session.started = Number(old.startWall)
    session.active = Number(old.lastActivity)
    session.date = date("%Y-%m-%d", session.active)
    session.streak, session.best = Number(old.streak), Number(old.best)
    session.outcomes, session.times = {}, {}
    for i, outcome in ipairs(Table(old.outcomes)) do session.outcomes[i] = outcome == 1 or outcome == true end
    for i, stamp in ipairs(Table(old.catchTimes)) do session.times[i] = stamp end
    return session
end

local function Statistics(old)
    local stats = ns.Branch("char", "stats")
    stats.days, stats.history = stats.days or {}, stats.history or {}
    for day, bucket in pairs(Table(old.daily)) do
        stats.days[day] = stats.days[day] or Bucket(Table(bucket))
    end
    local best = 0
    for _, entry in ipairs(Table(old.sessions)) do
        local session = Session(entry)
        best = math.max(best, session.best)
        if session.casts > 0 and #stats.history < MAX_SESSIONS then table.insert(stats.history, session) end
    end
    if old.session then
        stats.session = stats.session or Session(old.session)
        best = math.max(best, Number(old.session.best))
    end
    if old.lifetime and not stats.lifetime then
        stats.lifetime = Bucket(old.lifetime)
        stats.lifetime.best = best
    end
    local pos = old.pos
    if type(pos) == "table" and pos.point then
        ns.Branch("char", "points").dashboard = { pos.point, pos.relPoint or pos.point, Number(pos.x), Number(pos.y) }
    end
end

-- Store a value the way ns.Set would, without running change handlers during load.
local function Option(key, value)
    local def = ns.Options.byKey[key]
    if not def or value == nil or value == def.default then return end
    local db = def.scope == "account" and ns.account or ns.char
    if db.options[key] == nil then db.options[key] = value end
end

local RENAMED = { WatchDashboard = "Dashboard", WatchDashboardAlways = "DashboardAlways",
    EnhanceFishingSounds = "SoundBoost", TurnOnSound = "SoundForce", EasyLures = "EasyLures",
    FlyingCast = "CastFlying" }
local TIMER_STYLES = { solid = "mono" }
local POSITIONS = { above = true, below = true, left = true, right = true }
local SWITCHERS = { ["Equipment Manager"] = "equipment", ["Catchy Gear"] = "sets", Outfitter = "outfitter" }

local function Settings(old)
    local settings = Table(old.Settings)
    for from, to in pairs(RENAMED) do Option(to, settings[from]) end
    Option("TimerStyle", TIMER_STYLES[settings.CastTimerStyle])
    if POSITIONS[settings.CastTimerPosition] then Option("TimerPosition", settings.CastTimerPosition) end
    ns.char.switcher = ns.char.switcher or SWITCHERS[settings.OutfitManager]
    ns.char.fishingSeconds = ns.char.fishingSeconds or settings.TotalTimeFishing

    local minimap = Table(old.MinimapData)
    ns.account.minimapAngle = ns.account.minimapAngle or minimap.minimapPos
    if minimap.hide then Option("MinimapButton", false) end

    local where, places = Table(old.WatcherLocation), ns.Branch("char", "watcher")
    local function Place(prefix)
        local point = where[prefix .. "_point"]
        if not point then return end
        local x, y = where[prefix .. "_x"], where[prefix .. "_y"]
        return { point = x and y and { point, point, x, y } or nil, scale = where[prefix .. "_scale"] }
    end
    places.solo = places.solo or Place("solo")
    places.party = places.party or Place("grp")
    places.raid = places.raid or Place("grp")
end

local function Gear(old)
    local gear = old.Gear
    if type(gear) ~= "table" or not next(Table(gear.sets)) then return end
    local store = ns.Branch("char", "gear")
    if store.sets and next(store.sets) then return end
    store.sets, store.order = gear.sets, Table(gear.order)
    store.active, store.restore = gear.active, gear.restore
end

function Import.Character(old)
    Statistics(Table(old.Stats))
    Settings(old)
    Gear(old)
end

---------------------------------------------------------------- running it
local function Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for k, v in pairs(value) do copy[k] = Copy(v) end
    return copy
end

local notices = {}

-- Each part is marked done only if it succeeded, so a failure is retried next login.
function Import.Run()
    if type(Catchy_Info) == "table" and not ns.account.imported then
        local count = ns.Safe(Import.Account, Copy(Catchy_Info))
        if count then
            ns.account.imported = true
            notices[#notices + 1] = string.format(L["Imported %d recorded catches from the previous version."], count)
        end
    end
    if type(Catchy_Player) == "table" and not ns.char.imported then
        local ok = ns.Safe(function() Import.Character(Copy(Catchy_Player)) return true end)
        if ok then
            ns.char.imported = true
            notices[#notices + 1] = L["Imported this character's statistics and settings."]
            local outfit = type(Catchy_Outfits) == "table" and Catchy_Outfits.Outfit
            if type(outfit) == "table" and next(outfit) then
                notices[#notices + 1] = L["The old saved outfit could not be imported; please set it up again."]
            end
        end
    end
end

ns.Listen("ready", Import.Run)
ns.Listen("world", function()
    for _, notice in ipairs(notices) do ns.Print(notice) end
    notices = {}
end)
