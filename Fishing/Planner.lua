-- Decides what one click should do: use at most one item, otherwise cast.
-- An action is { kind = "item"|"toy"|"macro"|"spell"|"action", id, name, slot, text, lure }.
local _, ns = ...
local L, Api, Tackle = ns.L, ns.Api, ns.Tackle

local Planner = {}
ns.Planner = Planner

local queue, planners = {}, {}
local automatic = {} -- ordered item definitions
local lureAppliedAt
local pendingOpen -- quest fish waiting to be opened

local LURE_WAIT = 8

function Planner:AddPlanner(fn) planners[#planners + 1] = fn end

-- An item to use whenever it is usable: { id, toy, buff, option, when(), name, slot }
function Planner:AddItem(def)
    automatic[#automatic + 1] = def
end

function Planner:Queue(action) queue[#queue + 1] = action end
function Planner:Clear() queue = {} end

function Planner.Usable(def)
    if def.toy then
        if not Api.ToyUsable(def.id) then return false end
    elseif Api.ItemCount(def.id) <= 0 then
        return false
    end
    if def.option and not ns.Get(def.option) then return false end
    if def.when and not def.when() then return false end
    if Api.ItemCooldown(def.id) > 0 then return false end
    if def.buff and Api.HasBuff(def.buff) then return false end
    return true
end

local function ItemAction(def)
    return { kind = def.toy and "toy" or "item", id = def.id, slot = def.slot, lure = def.lure,
        name = def.name or Api.ItemName(def.id) }
end

local function First(list)
    for _, def in ipairs(list) do
        if Planner.Usable(def) then return ItemAction(def) end
    end
end

function Planner:LurePending()
    if not lureAppliedAt then return false end
    if Api.IsCasting() then return true end
    if GetTime() - lureAppliedAt >= LURE_WAIT or Tackle.PoleEnchant() then
        lureAppliedAt = nil
        return false
    end
    return true
end

function Planner:LureApplied() lureAppliedAt = GetTime() end
function Planner:ClearLure() lureAppliedAt = nil end

-- The lure (or lure hat) to apply now, if any.
function Planner:Lure()
    local slot = Tackle.EquippedPole()
    if not slot then return end
    local rank, bonus = ns.Skill:Current()
    if rank <= 0 then return end

    if Tackle.PoleEnchant() then return end
    local need = ns.Skill:Required()
    local shortfall = need and (need - rank - bonus) or 0
    local always = ns.Get("LureAlways")
    local wanted = always or shortfall > 0 or ns.Get("LureLastResort")
    if wanted then
        local lure = Tackle.ChooseLure(Tackle.LureInventory(rank), shortfall, always)
        if lure then
            return { kind = "item", id = lure.id, slot = slot, lure = true, name = Api.ItemName(lure.id) }
        end
        if ns.Get("LureHats") then
            for _, hat in ipairs(Tackle.HATS) do
                if Api.WornId(1) == hat.id and Api.ItemCooldown(hat.id) <= 0 then
                    return { kind = "macro", id = hat.id, lure = true, name = Api.ItemName(hat.id),
                        text = "/use 1\n/use " .. slot }
                end
            end
        end
    end
end

local QUEST_LURES = { { id = 58788, buff = 80534 }, { id = 58949, buff = 80868 },
    { id = 45902, buff = 45902 }, { id = 69907, buff = 99315 } }

local function Choose(self)
    if #queue == 0 then
        for _, fn in ipairs(planners) do ns.Safe(fn, self) end
    end
    if #queue > 0 then return queue[1] end
    if self:LurePending() then return "wait" end
    local action = First(automatic)
    if action then return action end
    if pendingOpen and ns.Get("AutoOpen") and Api.ItemCount(pendingOpen) > 0 then
        return { kind = "item", id = pendingOpen, name = Api.ItemName(pendingOpen), open = true }
    end
    if ns.Get("EasyLures") then
        for _, def in ipairs(QUEST_LURES) do
            if Planner.Usable(def) then return ItemAction(def) end
        end
        return self:Lure()
    end
end

-- The next item action, "wait" while a lure is landing, or nil to cast. Nothing is used
-- up until Consume is told the action was performed.
function Planner:Next()
    return Choose(self)
end

function Planner:Consume(action)
    if queue[1] == action then table.remove(queue, 1) end
    if action.open and action.id == pendingOpen then pendingOpen = nil end
    if action.lure then self:LureApplied() end
end

ns.Listen("catch", function(record)
    if ns.Catches.OPENABLE[record.id] then pendingOpen = record.id end
end)
ns.Listen("fishing:stop", function() Planner:Clear() end)
ns.Listen("cast:start", function() Planner:ClearLure() end)
ns.Listen("cast:failed", function() Planner:ClearLure() end)
ns.Listen("cast:interrupted", function() Planner:ClearLure() end)

ns.Option({ key = "AutoOpen", default = false, page = "casting", kind = "toggle",
    label = L["Open caught quest fish on the next cast"] })
ns.Option({ key = "EasyLures", default = false, page = "casting", kind = "toggle",
    label = L["Apply lures automatically"] })
ns.Option({ key = "LureAlways", default = false, page = "casting", kind = "toggle", parent = "EasyLures",
    label = L["Always use the best lure"] })
ns.Option({ key = "LureLastResort", default = false, page = "casting", kind = "toggle", parent = "EasyLures",
    label = L["Keep a lure on even when skill is enough"] })
ns.Option({ key = "LureHats", default = true, page = "casting", kind = "toggle", parent = "EasyLures",
    label = L["Use a fishing hat's lure when out of lures"] })
