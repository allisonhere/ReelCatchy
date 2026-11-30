-- Detects fishing channels and remembers the bobber tooltip.
-- Messages: cast:start(startTime, endTime), cast:stop, cast:interrupted
local _, ns = ...
local L, Api = ns.L, ns.Api

local Channel = { active = false }
ns.Channel = Channel

Channel.SPELL = 7620
local IDS = { [7620] = true, [7731] = true, [7732] = true, [18248] = true, [33095] = true,
    [51294] = true, [88868] = true, [131474] = true, [131490] = true, [394009] = true }

function Channel.SpellName()
    return Api.SpellName(Channel.SPELL) or PROFESSIONS_FISHING or "Fishing"
end

function Channel.BobberName() return L["Fishing Bobber"] end

function Channel.Matches(name, spellId)
    if spellId and IDS[spellId] then return true end
    return name ~= nil and (name == PROFESSIONS_FISHING or name == Channel.SpellName())
end

-- startTime, endTime when the player is channelling Fishing.
function Channel.Current()
    local name, startTime, endTime, spellId = Api.Channel()
    if name and Channel.Matches(name, spellId) then return true, startTime, endTime end
    return false
end

function Channel:Within(seconds)
    return self.active or (self.stoppedAt ~= nil and GetTime() - self.stoppedAt <= seconds)
end

local function Start()
    local fishing, startTime, endTime = Channel.Current()
    if not fishing then return end
    Channel.active, Channel.startedAt, Channel.endsAt = true, startTime or GetTime(), endTime
    ns.Emit("cast:start", Channel.startedAt, endTime)
end

local function Stop()
    if not Channel.active then return end
    Channel.active, Channel.stoppedAt = false, GetTime()
    ns.Emit("cast:stop")
end

ns.On("UNIT_SPELLCAST_CHANNEL_START", function(unit) if unit == "player" then Start() end end)
ns.On("UNIT_SPELLCAST_CHANNEL_UPDATE", function(unit)
    if unit ~= "player" or not Channel.active then return end
    local fishing, _, endTime = Channel.Current()
    if fishing then Channel.endsAt = endTime end
end)
ns.On("UNIT_SPELLCAST_CHANNEL_STOP", function(unit) if unit == "player" then Stop() end end)

local function Interrupted(unit, _, spellId)
    if unit ~= "player" then return end
    local ours = Api.Readable(spellId) and IDS[spellId]
    -- Other spells failing must not end a line that is still out.
    if not (ours or (Channel.active and not Channel.Current())) then return end
    Stop()
    ns.Emit("cast:interrupted")
end
ns.On("UNIT_SPELLCAST_INTERRUPTED", Interrupted)
ns.On("UNIT_SPELLCAST_FAILED", function(unit, _, spellId)
    if unit == "player" and Api.Readable(spellId) and IDS[spellId] then ns.Emit("cast:failed") end
end)

-- Pool names are learned from the tooltip the game shows over world objects.
local function TooltipTitle()
    if not (GameTooltip and GameTooltip:IsShown()) then return end
    local owner = GameTooltip.GetOwner and GameTooltip:GetOwner()
    if owner and owner ~= UIParent and owner ~= WorldFrame then return end
    local line = _G.GameTooltipTextLeft1
    local text = line and line:GetText()
    if text and Api.Readable(text) then return text end
end
Channel.TooltipTitle = TooltipTitle

local watcher = CreateFrame("Frame")
local elapsed = 0
watcher:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.2 then return end
    elapsed = 0
    if ns.char and ns.Get("BobberWatch") then
        local title = TooltipTitle()
        if title then ns.Pools:Remember(title) end
    end
end)

ns.Option({ key = "BobberWatch", default = true, page = "casting", kind = "toggle",
    label = L["Learn pool names from tooltips"] })
