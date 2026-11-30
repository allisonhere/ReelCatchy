-- The catch database: items (account wide) and counts per map and subzone.
--   account.catches.items[id] = { names = {[locale]=name}, icon, quality, color, quest, openable,
--                                 skill, skillBase, skillBonus }
--   account.catches.maps[mapId] = { total, skill, items = {[id]=count},
--                                   subs = {[key] = { names, total, skill, items }} }
local _, ns = ...
local L, Api, World = ns.L, ns.Api, ns.World

local Catches = {}
ns.Catches = Catches

local function Set(list)
    local set = {}
    for _, id in ipairs(list) do set[id] = true end
    return set
end

Catches.QUEST = Set({ 6717, 6718, 16967, 16968, 16969, 16970, 34865, 45328, 35313, 58856, 69914, 69956 })
Catches.OPENABLE = Set({ 45328, 35313, 58856, 69914, 69956 })
Catches.CONTEST = Set({ 19803, 19805, 19806, 19807 })
-- "Missed fish" junk. The item IDs still need to be confirmed in game; see docs/QUESTIONS.md.
Catches.MISSED = {}
local NEVER_COUNTED = Set({ 40199 })
-- Coins are recognised by icon file: gold (01, 02), silver (03, 04), copper (05, 06).
Catches.COIN_ICONS = { [133784] = "gold", [133785] = "gold", [133786] = "silver",
    [133787] = "silver", [133788] = "copper", [133789] = "copper" }

local session = {} -- [mapId][subKey][itemId] = count

local function Locale() return GetLocale and GetLocale() or "enUS" end

local function Root()
    local root = ns.Branch("account", "catches")
    root.items = root.items or {}
    root.maps = root.maps or {}
    return root
end
Catches.Root = Root

function Catches:Item(id) return Root().items[id] end
function Catches:Map(mapId) return Root().maps[mapId] end

function Catches:Name(id)
    local item = Root().items[id]
    local names = item and item.names
    return (names and (names[Locale()])) or Api.ItemName(id)
        or (names and (names.enUS or select(2, next(names)))) or string.format(L["Item %d"], id)
end

-- Compact fish name without the word "raw".
function Catches.ShortName(name)
    local raw = L["Raw"]
    local short = string.gsub(name, "^" .. raw .. "%s+", "")
    short = string.gsub(short, "%s+" .. raw .. "%s+", " ")
    return short
end

function Catches:Icon(id)
    local item = Root().items[id]
    return (item and item.icon) or Api.ItemIcon(id)
end

function Catches:IsCounted(id)
    local item = Root().items[id]
    return not ((item and item.quest) or self.QUEST[id] or self.CONTEST[id] or self.MISSED[id] or NEVER_COUNTED[id])
end

function Catches:IsHidden(id) return ns.Branch("account", "hidden")[id] == true end
function Catches:SetHidden(id, hidden)
    ns.Branch("account", "hidden")[id] = hidden and true or nil
    ns.Emit("catches:changed")
end

local function UpdateItem(catch)
    local items = Root().items
    local item = items[catch.id]
    if not item then
        item = { names = {} }
        items[catch.id] = item
    end
    local name, _, quality, icon, classID = Api.ItemInfo(catch.id)
    name = catch.name or name
    if name then item.names[Locale()] = name end
    item.icon = catch.icon or icon or item.icon
    item.quality = catch.quality or quality or item.quality
    local color = item.quality and item.quality ~= 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[item.quality]
    item.color = color and { color.r, color.g, color.b } or nil
    item.quest = (classID == 12 or Catches.QUEST[catch.id]) and true or item.quest
    item.openable = Catches.OPENABLE[catch.id] or item.openable
    local rank, bonus = ns.Skill:Current()
    if rank > 0 and (not item.skill or rank + bonus < item.skill) then
        item.skill, item.skillBase, item.skillBonus = rank + bonus, rank, bonus
    end
    return item
end

local function Add(bucket, id, quantity, counted)
    bucket.items[id] = (bucket.items[id] or 0) + quantity
    if counted then bucket.total = (bucket.total or 0) + quantity end
    local rank, bonus = ns.Skill:Current()
    if rank > 0 and (not bucket.skill or rank + bonus < bucket.skill) then bucket.skill = rank + bonus end
end

local function Merge(into, from)
    for id, count in pairs(from or {}) do into[id] = (into[id] or 0) + count end
end

-- Records stored under a subzone's name (imported data) move to its area key.
function Catches:Adopt(mapId, key, name)
    local map = Root().maps[mapId]
    local old = map and key ~= name and map.subs[name]
    if not old then return end
    local sub = map.subs[key]
    if not sub then
        map.subs[key] = old
    else
        Merge(sub.items, old.items)
        sub.total = (sub.total or 0) + (old.total or 0)
        if old.skill and (not sub.skill or old.skill < sub.skill) then sub.skill = old.skill end
    end
    map.subs[name] = nil
    local pooled = ns.Branch("account", "poolCatches")[mapId]
    if pooled and pooled[name] then
        pooled[key] = pooled[key] or {}
        Merge(pooled[key], pooled[name])
        pooled[name] = nil
    end
    for _, pool in ipairs(ns.Branch("account", "pools")[mapId] or {}) do
        if pool.sub == name then pool.sub = key end
    end
end

-- catch = { id, name, quantity, quality, icon, mapId?, subKey?, subName?, pool? }
function Catches:Record(catch)
    if not (catch and catch.id and catch.id > 0) then return end
    local mapId = catch.mapId or World.MapId() or 0
    local subKey, subName = catch.subKey, catch.subName
    if not subKey then subKey, subName = World.Subzone(mapId) end
    local quantity = math.max(1, catch.quantity or 1)
    self:Adopt(mapId, subKey, subName)

    UpdateItem(catch)
    local maps = Root().maps
    maps[mapId] = maps[mapId] or { total = 0, items = {}, subs = {} }
    local map = maps[mapId]
    local sub = map.subs[subKey]
    if not sub then
        sub = { total = 0, items = {}, names = {} }
        map.subs[subKey] = sub
    end
    sub.names[Locale()] = subName or sub.names[Locale()]

    local firstHere = not sub.items[catch.id]
    local counted = self:IsCounted(catch.id)
    Add(map, catch.id, quantity, counted)
    Add(sub, catch.id, quantity, counted)

    session[mapId] = session[mapId] or {}
    session[mapId][subKey] = session[mapId][subKey] or {}
    local s = session[mapId][subKey]
    s[catch.id] = (s[catch.id] or 0) + quantity

    if firstHere and ns.Get("AnnounceNew") then
        ns.Print(L["First %s caught in %s."], self:Name(catch.id), World.SubzoneName(subKey, sub.names))
    end

    local record = { id = catch.id, quantity = quantity, mapId = mapId, subKey = subKey,
        missed = self.MISSED[catch.id] == true, pool = catch.pool }
    -- Statistics and the catch map listen to this; Emit isolates their failures.
    ns.Emit("catch", record)
    return record
end

function Catches:SessionCounts(mapId, subKey)
    return session[mapId] and session[mapId][subKey] or {}
end

function Catches:ResetSession()
    session = {}
    ns.Emit("catches:changed")
end

function Catches:ResetAll()
    local root = Root()
    root.items, root.maps = {}, {}
    session = {}
    ns.Emit("catches:reset")
    ns.Emit("catches:changed")
end

-- Zones with catches: { mapId, name, total, items, subs }.
function Catches:Zones()
    local zones = {}
    for mapId, map in pairs(Root().maps) do
        zones[#zones + 1] = { mapId = mapId, name = World.MapName(mapId), total = map.total or 0,
            items = map.items, subs = map.subs }
    end
    return zones
end

-- itemId -> { total, places = { { mapId, subKey, name, zone, count } } }
function Catches:ByItem()
    local result = {}
    for mapId, map in pairs(Root().maps) do
        for key, sub in pairs(map.subs) do
            for id, count in pairs(sub.items) do
                local entry = result[id]
                if not entry then
                    entry = { total = 0, places = {} }
                    result[id] = entry
                end
                entry.total = entry.total + count
                entry.places[#entry.places + 1] = { mapId = mapId, subKey = key,
                    name = World.SubzoneName(key, sub.names), zone = World.MapName(mapId), count = count }
            end
        end
    end
    return result
end

-- Totals across the whole database: counted catches and distinct items.
function Catches:Totals()
    local total, distinct = 0, 0
    for _, map in pairs(Root().maps) do total = total + (map.total or 0) end
    for _ in pairs(Root().items) do distinct = distinct + 1 end
    return total, distinct
end

-- Ordering shared by the watcher and browser.
function Catches.Sort(list, byCount)
    table.sort(list, function(a, b)
        if byCount and a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    return list
end

local function RefreshNames(force)
    local pending = 0
    for id, item in pairs(Root().items) do
        if force or not item.names[Locale()] then
            local name = Api.ItemName(id)
            if name then
                item.names[Locale()] = name
            else
                pending = pending + 1
                if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
            end
        end
    end
    return pending
end

ns.On("GET_ITEM_INFO_RECEIVED", function(id, success)
    local item = ns.account and Root().items[id]
    if item and success then
        local name = Api.ItemName(id)
        if name then item.names[Locale()] = name end
    end
end)

ns.AddCommand("update", "update [force]", L["re-fetch stored fish names"], function(args)
    if args ~= "" and args ~= "force" then return false end
    local pending = RefreshNames(args == "force")
    ns.Print(L["Fish names refreshed; %d still loading."], pending)
end)

ns.AddCommand("reset", "reset session", L["clear this session's catch counts"], function(args)
    if args ~= "session" then return false end
    Catches:ResetSession()
    ns.Print(L["Session counts cleared."])
end)

ns.Option({ key = "AnnounceNew", default = true, page = "general", kind = "toggle",
    label = L["Announce first catches in a place"] })
ns.Option({ key = "SortByCount", default = true, page = "general", kind = "toggle", scope = "account",
    label = L["Sort fish by count"], tooltip = L["Otherwise fish are listed by name."],
    onChange = function() ns.Emit("catches:changed") end })

ns.Listen("catch", function(record)
    if not record.missed then ns.Emit("catch:landed", record) end
end)
