-- Fishing statistics per character: the current session, each day, lifetime, and a short
-- history of past sessions.
local _, ns = ...
local L = ns.L

local Stats = {}
ns.Stats = Stats

local IDLE_RESET, DUPLICATE, MAX_INTERVAL = 30 * 60, 0.5, 180
local MAX_SESSIONS, MAX_DAYS, RECENT = 30, 60, 20
local CHAT_AFTER_CAST, CHAT_AFTER_CHANNEL, GOLD_WINDOW = 45, 5, 20

local cast -- the unresolved or latest cast

local function Blank()
    return { casts = 0, catches = 0, misses = 0, gold = 0, interrupted = 0, unlooted = 0,
        biteSum = 0, biteCount = 0, gapSum = 0, gapCount = 0, items = {}, zones = {} }
end

local function Today() return date("%Y-%m-%d") end

local function Root() return ns.Branch("char", "stats") end

local function NewSession()
    local session = Blank()
    session.started, session.active, session.date = time(), time(), Today()
    session.streak, session.best, session.outcomes, session.times = 0, 0, {}, {}
    return session
end

local function Archive(session)
    if not session or session.casts == 0 then return end
    local history = Root().history
    table.insert(history, 1, session)
    while #history > MAX_SESSIONS do table.remove(history) end
end

function Stats:Session()
    local root = Root()
    root.history = root.history or {}
    local session = root.session
    if not session or session.date ~= Today() or time() - session.active > IDLE_RESET then
        Archive(session)
        session = NewSession()
        root.session = session
        cast = nil
    end
    return session
end

-- The current session, for display.
function Stats:Peek()
    return self:Session()
end

function Stats:Lifetime()
    local root = Root()
    root.lifetime = root.lifetime or Blank()
    return root.lifetime
end

function Stats:Day(day)
    local root = Root()
    root.days = root.days or {}
    day = day or Today()
    if not root.days[day] then
        root.days[day] = Blank()
        local keys = {}
        for key in pairs(root.days) do keys[#keys + 1] = key end
        table.sort(keys)
        for i = 1, #keys - MAX_DAYS do root.days[keys[i]] = nil end
    end
    return root.days[day]
end

function Stats:Reset()
    Root().session = NewSession()
    cast = nil
    ns.Emit("stats")
end

local function Each(fn)
    fn(Stats:Session())
    fn(Stats:Day())
    fn(Stats:Lifetime())
end

local function Bump(field, amount)
    Each(function(bucket) bucket[field] = (bucket[field] or 0) + (amount or 1) end)
end

local function Zone(bucket, mapId)
    bucket.zones[mapId] = bucket.zones[mapId] or { casts = 0, catches = 0 }
    return bucket.zones[mapId]
end

local function Outcome(success)
    local session = Stats:Session()
    table.insert(session.outcomes, success)
    while #session.outcomes > RECENT do table.remove(session.outcomes, 1) end
    if success then
        session.streak = session.streak + 1
        session.best = math.max(session.best, session.streak)
        local life = Stats:Lifetime()
        life.best = math.max(life.best or 0, session.streak)
    else
        session.streak = 0
    end
end

local function Resolve(kind)
    if not cast or cast.resolved then return false end
    cast.resolved = kind
    return true
end

function Stats:CastStart(now)
    if cast and now - cast.time < DUPLICATE then return end
    local session = self:Session()
    if cast then
        if Resolve("unlooted") then
            Bump("unlooted")
            Outcome(false)
        end
        local gap = now - cast.time
        if gap <= MAX_INTERVAL then
            Bump("gapSum", gap)
            Bump("gapCount")
        end
    end
    local mapId = ns.World.MapId() or 0
    cast = { time = now, mapId = mapId, loot = {}, chat = {} }
    session.active = time()
    Each(function(bucket)
        bucket.casts = bucket.casts + 1
        local zone = Zone(bucket, mapId)
        zone.casts = zone.casts + 1
    end)
    ns.Emit("stats")
end

local function Landed(now)
    if not Resolve("catch") then return end
    local session = Stats:Session()
    session.active = time()
    Each(function(bucket)
        bucket.catches = bucket.catches + 1
        local zone = Zone(bucket, cast.mapId)
        zone.catches = zone.catches + 1
    end)
    Bump("biteSum", math.max(0, now - cast.time))
    Bump("biteCount")
    table.insert(session.times, time())
    while #session.times > RECENT do table.remove(session.times, 1) end
    Outcome(true)
end

function Stats:Miss()
    if not Resolve("miss") then return end
    Bump("misses")
    Outcome(false)
    ns.Emit("stats")
end

-- Loot window and chat can both report an item, in either order, so each source keeps
-- its own total and only growth of the larger one is counted.
function Stats:Item(source, id, quantity, now)
    if not cast then return end
    if ns.Catches.MISSED[id] then return self:Miss() end
    local before = math.max(cast.loot[id] or 0, cast.chat[id] or 0)
    cast[source][id] = (cast[source][id] or 0) + quantity
    local grown = math.max(cast.loot[id] or 0, cast.chat[id] or 0) - before
    if grown <= 0 then return end
    Landed(now)
    Each(function(bucket) bucket.items[id] = (bucket.items[id] or 0) + grown end)
    ns.Emit("stats")
end

function Stats:Interrupted()
    if Resolve("interrupted") then
        Bump("interrupted")
        Outcome(false)
        ns.Emit("stats")
    end
end

function Stats.Rate(bucket)
    return bucket.casts > 0 and bucket.catches / bucket.casts or 0
end

function Stats.RollingRate(session)
    local n, hits = #(session.outcomes or {}), 0
    for _, ok in ipairs(session.outcomes or {}) do if ok then hits = hits + 1 end end
    return n > 0 and hits / n or 0, n
end

-- Seconds between the session start and its last activity (or now, while fishing).
function Stats:Duration()
    local session = self:Peek()
    local last = ns.Mode.on and time() or session.active
    return math.max(0, (last or 0) - (session.started or 0))
end

function Stats.PerHour(catches, seconds)
    return seconds >= 60 and catches * 3600 / seconds or 0
end

ns.Listen("cast:start", function() Stats:CastStart(GetTime()) end)
ns.Listen("cast:interrupted", function() Stats:Interrupted() end)
ns.Listen("cast:failed", function()
    if cast and not ns.Channel.active and GetTime() - cast.time < 2 then Stats:Interrupted() end
end)
ns.Listen("loot:fishing", function(items)
    for _, item in ipairs(items) do Stats:Item("loot", item.id, item.quantity, GetTime()) end
end)

local function Pattern(format)
    local pattern = string.gsub(format, "[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
    pattern = string.gsub(pattern, "%%s", "(.-)")
    pattern = string.gsub(pattern, "%%d", "(%%d+)")
    return "^" .. pattern .. "$"
end

-- item ID and quantity when a loot chat line describes the player's own loot.
function Stats.ParseChat(message)
    for _, format in ipairs({ LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_PUSHED_SELF_MULTIPLE,
        LOOT_ITEM_SELF, LOOT_ITEM_PUSHED_SELF }) do
        local link, count = string.match(message, Pattern(format))
        if link then return ns.Api.ItemId(link), tonumber(count) or 1 end
    end
end

ns.On("CHAT_MSG_LOOT", function(message)
    if not (cast and ns.Api.Readable(message)) then return end
    local now = GetTime()
    if now - cast.time > CHAT_AFTER_CAST or not ns.Channel:Within(CHAT_AFTER_CHANNEL) then return end
    local id, count = Stats.ParseChat(message)
    if id then Stats:Item("chat", id, count, now) end
end)

ns.On("UI_ERROR_MESSAGE", function(_, message)
    if message and ns.Api.Readable(message) and message == ERR_FISH_ESCAPED then Stats:Miss() end
end)

local money
ns.On("LOOT_OPENED", function()
    if ns.Channel:Within(GOLD_WINDOW) and GetMoney then money = GetMoney() end
end)
ns.On("LOOT_CLOSED", function()
    if not money then return end
    local before = money
    money = nil
    C_Timer.After(0.5, function()
        local gained = GetMoney() - before
        if gained > 0 then
            Bump("gold", gained)
            ns.Emit("stats")
        end
    end)
end)

ns.Listen("catches:reset", function() cast = nil end)
