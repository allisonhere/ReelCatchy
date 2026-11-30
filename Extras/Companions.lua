-- "Just for fun" helpers while fishing: fish tracking, a drink and a companion pet.
local _, ns = ...
local L, Api = ns.L, ns.Api

local FIND_FISH = 43308
local DRINK = { id = 34832, buff = 45694 }
local THEMED = { 18839, 24388, 24389, 26050, 26056, 31575, 33226, 55386, 63559, 70257, 70258,
    70259, 70260, 84441, 86445, 126579 }
local PET_DELAY, PET_RETRY, PET_TRIES = 2, 3, 10

local function Fun() return ns.Get("FunItems") end

---------------------------------------------------------------- find fish
local function Saved() return ns.Branch("char", "restore_tracking") end

local function EnableTracking()
    if not (ns.Mode.on and Fun() and ns.Get("FindFish")) then return end
    if Api.IsCasting() or ns.Channel.active then return end -- wait until the cast is over
    local index, active = Api.Tracking(FIND_FISH)
    if index and not active then
        Api.SetTracking(index, true)
        Saved().findFish = true
    end
end

-- Undo only what this addon turned on, including after a logout.
local function RestoreTracking()
    if not (ns.char and Saved().findFish) or ns.contestTracking then return end
    local index, active = Api.Tracking(FIND_FISH)
    if index then
        if active then Api.SetTracking(index, false) end
        Saved().findFish = nil
    end
end

ns.Listen("fishing:start", function() C_Timer.After(0.5, EnableTracking) end)
ns.Listen("cast:stop", function() C_Timer.After(0.2, EnableTracking) end)
ns.Listen("fishing:stop", RestoreTracking)
ns.Listen("world", RestoreTracking)
ns.Listen("logout", RestoreTracking)

---------------------------------------------------------------- drink
ns.Planner:AddItem({ id = DRINK.id, buff = DRINK.buff, option = "Drink", when = Fun })

---------------------------------------------------------------- PvP off
local function SetPvP(on)
    if not (C_PvP and C_PvP.SetPVP) then return false end
    -- The client restricts this call; a refusal must not break anything else.
    return pcall(C_PvP.SetPVP, on and 1 or nil)
end

local function PvPOff()
    if not (ns.Mode.on and Fun() and ns.Get("PvPOff")) or Api.InCombat() then return end
    if GetPVPDesired and GetPVPDesired() and SetPvP(false) then
        ns.Branch("char", "restore_pvp").wasOn = true
    end
end

-- Turn PvP back on only if this addon turned it off.
local function RestorePvP()
    if not ns.char then return end
    local saved = ns.Branch("char", "restore_pvp")
    if not saved.wasOn or Api.InCombat() then return end
    if SetPvP(true) then saved.wasOn = nil end
end

ns.Listen("fishing:start", PvPOff)
ns.Listen("fishing:stop", RestorePvP)
ns.Listen("world", RestorePvP)
ns.Listen("logout", RestorePvP)
ns.On("PLAYER_REGEN_ENABLED", function()
    if ns.char and not ns.Mode.on then RestorePvP() end
end)

---------------------------------------------------------------- pets
local previousPet

local function Journal() return C_PetJournal end

-- Collected pets as { guid, name, creature }.
local function Owned()
    local list, J = {}, Journal()
    if not (J and J.GetNumPets and J.GetPetInfoByIndex) then return list end
    for i = 1, J.GetNumPets() do
        local guid, _, owned, custom, _, _, _, name, _, _, creature = J.GetPetInfoByIndex(i)
        if guid and owned then list[#list + 1] = { guid = guid, name = custom or name, creature = creature } end
    end
    return list
end

local function Themed(creature)
    for _, id in ipairs(THEMED) do if id == creature then return true end end
    return false
end

local function Candidates()
    local mode, chosen = ns.Get("PetMode"), ns.Get("PetChoices")
    local list = {}
    if mode == "none" then return list end
    for _, pet in ipairs(Owned()) do
        if mode == "all" or (mode == "themed" and Themed(pet.creature))
            or (mode == "chosen" and chosen[pet.guid]) then
            list[#list + 1] = pet.guid
        end
    end
    return list
end

local function Ready()
    return not (Api.InCombat() or (IsMounted and IsMounted()) or (IsFlying and IsFlying()))
end

local function Summon(tries)
    if not (ns.Mode.on and Fun()) or tries <= 0 then return end
    if not Ready() or Api.IsCasting() or ns.Channel.active then
        C_Timer.After(PET_RETRY, function() Summon(tries - 1) end)
        return
    end
    local list = Candidates()
    if #list == 0 then return end
    local J = Journal()
    local guid = list[math.random(#list)]
    local current = J.GetSummonedPetGUID and J.GetSummonedPetGUID()
    if guid == current then return end
    local saved = ns.Branch("char", "restore_pet")
    if saved.guid == nil then saved.guid = current or false end
    previousPet = saved.guid
    J.SummonPetByGUID(guid)
end

local function RestorePet()
    if not ns.char then return end
    local saved = ns.Branch("char", "restore_pet")
    if saved.guid == nil or Api.InCombat() then return end
    local J = Journal()
    if J and J.SummonPetByGUID then
        local current = J.GetSummonedPetGUID and J.GetSummonedPetGUID()
        if saved.guid then
            if current ~= saved.guid then J.SummonPetByGUID(saved.guid) end
        elseif current then
            J.SummonPetByGUID(current) -- summoning the active pet dismisses it
        end
    end
    saved.guid = nil
end

ns.Listen("fishing:start", function() C_Timer.After(PET_DELAY, function() Summon(PET_TRIES) end) end)
ns.Listen("fishing:stop", RestorePet)
ns.Listen("world", function() C_Timer.After(3, RestorePet) end)

---------------------------------------------------------------- options
ns.Option({ key = "FunItems", default = true, page = "fun", kind = "toggle",
    label = L["Use items that are just for fun"] })
ns.Option({ key = "FindFish", default = true, page = "fun", kind = "toggle", parent = "FunItems",
    label = L["Track fish on the minimap while fishing"] })
ns.Option({ key = "Drink", default = true, page = "fun", kind = "toggle", parent = "FunItems",
    label = L["Keep the fishing drink buff up"] })
ns.Option({ key = "PvPOff", default = false, page = "fun", kind = "toggle", parent = "FunItems",
    label = L["Turn PvP off while fishing"],
    tooltip = L["PvP is turned back on afterwards. The game keeps you flagged for a while after turning it off."] })
ns.Option({ key = "PetMode", default = "themed", page = "fun", kind = "choice", parent = "FunItems",
    label = L["Companion while fishing"], choices = { { "none", L["None"] }, { "all", L["Any pet"] },
        { "themed", L["Fishing themed"] }, { "chosen", L["Chosen pets"] } } })
ns.Option({ key = "PetChoices", default = {}, page = "fun", kind = "multi", parent = "FunItems",
    label = L["Chosen pets"], available = function() return ns.Get("PetMode") == "chosen" end,
    unavailable = L["Set the companion to 'Chosen pets' first."],
    choices = function()
        local list = {}
        for _, pet in ipairs(Owned()) do list[#list + 1] = { pet.guid, pet.name or pet.guid } end
        table.sort(list, function(a, b) return a[2] < b[2] end)
        return list
    end })
