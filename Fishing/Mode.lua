-- The fishing mode: one on/off state, plus the game settings overridden while it is on.
-- Messages: fishing:start, fishing:stop
local _, ns = ...
local L, Api, World, Tackle = ns.L, ns.Api, ns.World, ns.Tackle

local Mode = { on = false }
ns.Mode = Mode

---------------------------------------------------------------- game setting overrides
-- Original values are saved, so a logout or crash while fishing is repaired later.
local CVars = {}
ns.CVars = CVars

local function Saved() return ns.Branch("char", "restore") end

function CVars:Override(name, value)
    local current = Api.GetCVar(name)
    if current == nil then return end
    local saved = Saved()
    if saved[name] == nil then saved[name] = current end
    Api.SetCVar(name, tostring(value))
end

function CVars:RestoreAll()
    local saved = Saved()
    for name, value in pairs(saved) do
        Api.SetCVar(name, value)
        saved[name] = nil
    end
end

local function ApplyOverrides()
    CVars:Override("autointeract", 0)
    if not ns.Get("SoundBoost") then return end
    if ns.Get("SoundForce") then CVars:Override("Sound_EnableAllSound", 1) end
    CVars:Override("Sound_EnableSFX", 1)
    CVars:Override("Sound_MasterVolume", ns.Get("SoundVolume") / 100)
    CVars:Override("Sound_SFXVolume", 1)
    CVars:Override("Sound_MusicVolume", 0)
    CVars:Override("Sound_AmbienceVolume", 0)
    CVars:Override("Sound_EnableSoundWhenGameIsInBG", 1)
    if ns.Get("MoreParticles") then CVars:Override("graphicsParticleDensity", 5) end
end

---------------------------------------------------------------- state
local anchor -- where and when the last cast happened

local function MarkCast()
    local x, y, instance = World.PlayerYards()
    anchor = { x = x, y = y, instance = instance, time = GetTime() }
end

function Mode:Start()
    if self.on then return end
    self.on = true
    MarkCast()
    ApplyOverrides()
    ns.Emit("fishing:start")
    self.frame:Show()
end

function Mode:Stop()
    if not self.on then return end
    self.on = false
    self.frame:Hide()
    CVars:RestoreAll()
    ns.Emit("fishing:stop")
end

-- Should movement or inactivity end fishing now?
function Mode:Check()
    if not self.on or Api.InCombat() or not anchor then return end
    local idle = ns.Get("IdleLimit")
    if ns.Channel.active then
        anchor.time = GetTime()
    elseif idle > 0 and GetTime() - anchor.time > idle then
        return self:Stop()
    end
    local limit = ns.Get("WalkDistance")
    if limit > 0 and anchor.x then
        local x, y, instance = World.PlayerYards()
        if x and (instance ~= anchor.instance
            or (x - anchor.x) ^ 2 + (y - anchor.y) ^ 2 > limit * limit) then
            self:Stop()
        end
    end
end

Mode.frame = CreateFrame("Frame")
Mode.frame:Hide()
local elapsed = 0
Mode.frame:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.5 then return end
    elapsed = 0
    Mode:Check()
end)

ns.Listen("cast:start", function()
    MarkCast()
    Mode:Start()
end)

-- A recast interrupts the previous channel, so wait before treating it as a stop.
ns.Listen("cast:interrupted", function()
    C_Timer.After(0.5, function()
        if not ns.Channel.active then Mode:Stop() end
    end)
end)

local hadPole, wasDressed
local function EquipmentChanged()
    local pole = Tackle.HasPole()
    local dressed = Tackle.IsDressed(ns.Get("PartialGear"))
    if wasDressed ~= nil then -- the first check after loading only records the state
        if hadPole and not pole then
            Mode:Stop()
        elseif dressed and not wasDressed and ns.Get("GearStartsFishing") then
            Mode:Start()
        end
    end
    hadPole, wasDressed = pole, dressed
end
Mode.EquipmentChanged = EquipmentChanged

ns.Listen("equipment", EquipmentChanged)
ns.Listen("world", function()
    CVars:RestoreAll() -- left over from a previous session
    EquipmentChanged()
end)
ns.Listen("logout", function()
    Mode:Stop()
    CVars:RestoreAll()
end)
-- Total time spent fishing, for the watcher.
local startedAt
ns.Listen("fishing:start", function() startedAt = GetTime() end)
ns.Listen("fishing:stop", function()
    if startedAt then
        ns.char.fishingSeconds = (ns.char.fishingSeconds or 0) + (GetTime() - startedAt)
        startedAt = nil
    end
end)

-- seconds for this visit, seconds in total
function Mode:Elapsed()
    local visit = startedAt and (GetTime() - startedAt) or 0
    return visit, (ns.char.fishingSeconds or 0) + visit
end

ns.AddCommand("fishing", "fishing [start|stop]", L["start or stop fishing mode"], function(args)
    if args == "" or args == "start" then
        Mode:Start()
    elseif args == "stop" then
        Mode:Stop()
    else
        return false
    end
end)

local function Yards(value) return value == 0 and L["Off"] or string.format(L["%d yd"], value) end

ns.Option({ key = "GearStartsFishing", default = true, page = "general", kind = "toggle",
    label = L["Start fishing when you put fishing gear on"] })
ns.Option({ key = "WalkDistance", default = 20, min = 0, max = 100, step = 5, page = "general",
    kind = "slider", label = L["Stop after walking"], format = Yards })
ns.Option({ key = "IdleLimit", default = 60, min = 0, max = 120, step = 15, page = "general",
    kind = "slider", label = L["Stop after idle time"],
    format = function(v) return v == 0 and L["Off"] or string.format(L["%d s"], v) end })

ns.Option({ key = "SoundBoost", default = false, page = "casting", kind = "toggle",
    label = L["Make the bobber easier to hear"],
    tooltip = L["While fishing, raises effects, mutes music and ambience, then restores your settings."],
    onChange = function() if Mode.on then CVars:RestoreAll() ApplyOverrides() end end })
ns.Option({ key = "SoundVolume", default = 100, min = 0, max = 100, step = 5, page = "casting",
    kind = "slider", parent = "SoundBoost", label = L["Master volume while fishing"],
    format = function(v) return v .. "%" end })
ns.Option({ key = "SoundForce", default = false, page = "casting", kind = "toggle", parent = "SoundBoost",
    label = L["Turn sound on even if it is muted"] })
ns.Option({ key = "MoreParticles", default = false, page = "casting", kind = "toggle", parent = "SoundBoost",
    label = L["Raise particle density to spot pools"] })
