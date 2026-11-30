-- Quest-fish alerts: a sound and a progress toast when a tracked quest fish is caught.
local _, ns = ...
local L, Api = ns.L, ns.Api

local Quests = {}
ns.Quests = Quests

-- item -> goal, or the quests that use it as { questId, goal } pairs.
Quests.ITEMS = {
    [202072] = { goal = 100 },
    [202073] = { goal = 25 },
    [202074] = { goal = 1 },
    [200080] = { quests = { { 70794, 3 }, { 70795, 6 } } },
    [200081] = { quests = { { 70796, 3 }, { 70797, 6 } } },
    [200082] = { quests = { { 70798, 3 }, { 70799, 6 } } },
    [200083] = { quests = { { 70800, 3 }, { 70801, 6 } } },
    [200084] = { quests = { { 70802, 3 }, { 70803, 6 } } },
}

-- The goal that currently applies to an item, or nil.
function Quests:Goal(id)
    local entry = self.ITEMS[id]
    if not entry then return end
    if entry.goal then return entry.goal end
    for _, pair in ipairs(entry.quests) do
        if C_QuestLog and C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(pair[1]) then return pair[2] end
    end
end

ns.Listen("catch", function(record)
    if not ns.Get("QuestHelpers") or not ns.Get("QuestAlerts") then return end
    local goal = Quests:Goal(record.id)
    if not goal then return end
    C_Timer.After(0.5, function()
        Api.PlaySound(SOUNDKIT and SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01 or 6199)
        ns.Kit.Toast(L["Quest fish caught"], record.id,
            string.format("%d / %d", math.min(Api.ItemCount(record.id), goal), goal))
    end)
end)

ns.Option({ key = "QuestHelpers", default = true, page = "fun", kind = "toggle",
    label = L["Fishing quest helpers"] })
ns.Option({ key = "QuestAlerts", default = true, page = "fun", kind = "toggle", parent = "QuestHelpers",
    label = L["Alert when a quest fish is caught"] })
