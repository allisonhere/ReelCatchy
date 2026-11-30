-- Passive lure information for the fishing dashboard. Never selects or uses an item.
local _, ns = ...
local L, Api, Tackle = ns.L, ns.Api, ns.Tackle

local Status = {}
ns.LureStatus = Status

local function Remaining(seconds)
    if type(seconds) ~= "number" or seconds <= 0 then return nil end
    seconds = math.ceil(seconds)
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function Read()
    local auto = ns.Get("EasyLures")
    local autoLabel = auto and L["Auto-lure on"] or L["Auto-lure off"]
    if not Tackle.HasPole() then
        return L["No fishing pole"], auto and L["Equip a pole to use auto-lure"] or autoLabel, "idle"
    end
    local active, remaining = Tackle.PoleEnchant()
    if active then
        local timer = Remaining(remaining)
        return L["Pole lure"] .. (timer and ("  " .. timer) or ""), autoLabel, "active"
    end
    local none = L["No lure active"]
    if not auto then return none, autoLabel, "idle" end
    if Api.InCombat() then return none, L["Auto-lure paused during combat"], "idle" end
    if not ns.Get("EasyCast") then return none, L["Turn on double-click casting to apply lures"], "idle" end
    if IsMounted and IsMounted() then
        if not ns.Get("CastMounted") then return none, L["Dismount to apply a lure"], "idle" end
        if IsFlying and IsFlying() and not ns.Get("CastFlying") then return none, L["Land to apply a lure"], "idle" end
    end
    if ns.Planner:LurePending() then return L["Applying lure"], L["Waiting for it to finish"], "pending" end
    local rank, bonus = ns.Skill:Current()
    if rank <= 0 then return none, L["Fishing skill is not available yet"], "idle" end
    local need = ns.Skill:Required()
    if not (ns.Get("LureAlways") or ns.Get("LureLastResort")) and (not need or rank + bonus >= need) then
        return none, L["Skill is sufficient for this area"], "idle"
    end
    if #Tackle.LureInventory(rank) == 0 then return none, L["No usable lures in your bags"], "idle" end
    return none, L["A lure goes on with your next double-click"], "pending"
end

-- label, detail, "active"|"pending"|"idle"
function Status:Get()
    -- Enchant data can be restricted during combat on modern clients.
    local ok, label, detail, kind = pcall(Read)
    if ok then return label, detail, kind end
    return L["Lure status unavailable"], L["Waiting for readable fishing data"], "idle"
end
