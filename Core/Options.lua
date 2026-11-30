-- Saved variables and the option registry.
-- Every option is declared once; only values that differ from the default are stored.
local _, ns = ...
local L = ns.L

local SCHEMA = 1

local Options = { list = {}, byKey = {} }
ns.Options = Options

local function Prepare(db)
    db = type(db) == "table" and db or {}
    db.schema = db.schema or SCHEMA
    db.options = db.options or {}
    return db
end

-- ns.account and ns.char are the two saved tables. Modules add their own branches
-- with ns.Branch so that a missing branch is never an error.
function ns.Branch(scope, key)
    local db = scope == "account" and ns.account or ns.char
    db[key] = db[key] or {}
    return db[key]
end

local function LoadDatabases()
    ReelCatchyAccountDB = Prepare(ReelCatchyAccountDB)
    ReelCatchyCharDB = Prepare(ReelCatchyCharDB)
    ns.account, ns.char = ReelCatchyAccountDB, ReelCatchyCharDB
end

-- def = { key, default, scope = "char"|"account", page, kind = "toggle"|"slider"|"choice"|"multi"|"text"|nil,
--         label, tooltip, parent, hideWhenOff, min, max, step, format, choices, visible, available,
--         unavailable, onChange }
function Options:Add(def)
    assert(def.key and not self.byKey[def.key], "duplicate or unnamed option " .. tostring(def.key))
    def.scope = def.scope or "char"
    self.byKey[def.key] = def
    self.list[#self.list + 1] = def
    return def
end

function ns.Option(def) return Options:Add(def) end

local function Same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if b[k] ~= v then return false end end
    for k, v in pairs(b) do if a[k] ~= v then return false end end
    return true
end

local function Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for k, v in pairs(value) do copy[k] = v end
    return copy
end

local function Store(def)
    local db = def.scope == "account" and ns.account or ns.char
    return db and db.options
end

function ns.Get(key)
    local def = Options.byKey[key]
    if not def then error("unknown option " .. tostring(key), 2) end
    local store = Store(def)
    local value = store and store[key]
    if value == nil then return Copy(def.default) end
    return value
end

function ns.Set(key, value)
    local def = Options.byKey[key]
    if not def then error("unknown option " .. tostring(key), 2) end
    if def.kind == "slider" then
        value = math.max(def.min, math.min(def.max, tonumber(value) or def.default))
    end
    local old = ns.Get(key)
    local store = Store(def)
    if Same(value, def.default) then store[key] = nil else store[key] = Copy(value) end
    if not Same(old, value) then
        if def.onChange then ns.Safe(def.onChange, value) end
        ns.Emit("option", key, value)
    end
end

-- Is the option usable now? Returns false and a reason when a parent is off or the
-- client cannot support it.
function Options:State(def)
    if def.available and not def.available() then
        return false, def.unavailable or L["Not available on this client or character."]
    end
    local parentKey = def.parent
    while parentKey do
        local parent = self.byKey[parentKey]
        if not parent then break end
        if not ns.Get(parentKey) then
            return false, string.format(L["Turn on '%s' first."], parent.label or parentKey)
        end
        parentKey = parent.parent
    end
    return true
end

function Options:Visible(def)
    if def.visible and not def.visible() then return false end
    if def.hideWhenOff and def.parent and not ns.Get(def.parent) then return false end
    return true
end

-- Options of one page: loose options first, then each parent followed by its children.
function Options:ForPage(page)
    local children, roots = {}, {}
    for _, def in ipairs(self.list) do
        if def.page == page and def.kind then
            local parent = def.parent and self.byKey[def.parent]
            if parent and parent.page == page then
                children[def.parent] = children[def.parent] or {}
                table.insert(children[def.parent], def)
            else
                roots[#roots + 1] = def
            end
        end
    end
    local ordered = {}
    local function Push(def, depth)
        ordered[#ordered + 1] = { def = def, depth = depth }
        for _, child in ipairs(children[def.key] or {}) do Push(child, depth + 1) end
    end
    for _, def in ipairs(roots) do if not children[def.key] then Push(def, 0) end end
    for _, def in ipairs(roots) do if children[def.key] then Push(def, 0) end end
    return ordered
end

ns.Option({ key = "LoadMessage", default = true, page = "general", kind = "toggle", scope = "account",
    label = L["Show a message when loaded"] })

ns.Listen("ready", LoadDatabases)
