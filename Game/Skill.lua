-- Fishing skill, zone requirements, catch chance and skill-up estimates.
local _, ns = ...
local L = ns.L

local Skill = {}
ns.Skill = Skill

local FISHING_SKILL_LINE = 356

local cache = { rank = 0, bonus = 0, max = 0 }

local function Read()
    if C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID then
        local info = C_SkillInfo.GetSkillLineInfoByID(FISHING_SKILL_LINE)
        if info and info.rank and info.rank > 0 then
            return info.rank, (info.modifier or 0) + (info.tempPoints or 0), info.maxRank or 0
        end
    end
    if GetProfessions and GetProfessionInfo then
        local fishing = select(4, GetProfessions())
        if fishing then
            local _, _, rank, max, _, _, _, bonus = GetProfessionInfo(fishing)
            return rank, bonus or 0, max or 0
        end
    end
end

function Skill:Refresh()
    local rank, bonus, max = Read()
    if not rank then return end
    local changed = rank ~= cache.rank or bonus ~= cache.bonus or max ~= cache.max
    local first, gained = cache.rank == 0, rank > cache.rank
    cache.rank, cache.bonus, cache.max = rank, bonus, max
    if changed then
        if first then ns.Emit("skill:ready") end
        ns.Emit("skill", gained and not first)
    end
end

function Skill:Current()
    if cache.rank == 0 then self:Refresh() end
    return cache.rank, cache.bonus, cache.max
end

-- Skill at which fish stop getting away, per zone. Pairs of { classic map ID, retail
-- map ID }. These are community figures for the original zones; verify them in game.
local ZONES = {
    [25] = { 1411, 1, 1412, 7, 1420, 18, 1426, 27, 1429, 37, 1438, 57 },
    [75] = { 1413, 10, 1421, 21, 1432, 48, 1436, 52, 1439, 62, 1453, 84, 1454, 85, 1455, 87,
        1456, 88, 1457, 89, 1458, 90 },
    [150] = { 1424, 25, 1431, 47, 1433, 49, 1437, 56, 1440, 63, 1442, 65 },
    [225] = { 1416, nil, 1417, 14, 1434, 224, 50, 210, 1435, 51, 1443, 66, 1445, 70 },
    [300] = { 1418, 15, 1425, 26, 1441, 64, 1444, 69, 1446, 71, 1447, 76 },
    [375] = { 1422, 22, 1448, 77, 1449, 78, 1450, 80 },
    [425] = { 1423, 23, 1428, 36, 1430, 42, 1451, 81, 1452, 83, 1419, 17, 1427, 32 },
}

local required = {}
for level, ids in pairs(ZONES) do
    for _, mapId in pairs(ids) do required[mapId] = level end
end

function Skill:Required(mapId)
    return required[mapId or ns.World.MapId() or 0]
end

-- Fraction 0..1 of hooked fish expected to be landed.
function Skill:CatchChance(skill, need)
    if not need or need <= 0 then return 1 end
    local ratio = math.max(0, skill or 0) / need
    return math.min(1, ratio * ratio)
end

-- Expected catches for the next skill point: { upper skill bound, catches }.
-- A coarse estimate; replace with measured data when available.
local PER_POINT = { { 100, 1 }, { 150, 2 }, { 200, 3 }, { 250, 4 }, { 300, 6 }, { 375, 8 }, { 450, 10 } }

function Skill:CatchesPerPoint(rank)
    for _, row in ipairs(PER_POINT) do
        if rank < row[1] then return row[2] end
    end
    return PER_POINT[#PER_POINT][2]
end

-- Persisted count of catches since the last skill point.
function Skill:Progress()
    local rank = self:Current()
    local since = ns.char and ns.char.sinceSkillUp or 0
    return since, self:CatchesPerPoint(rank)
end

ns.Listen("catch:landed", function() ns.char.sinceSkillUp = (ns.char.sinceSkillUp or 0) + 1 end)
ns.Listen("skill", function(gained) if gained then ns.char.sinceSkillUp = 0 end end)

ns.On("SKILL_LINES_CHANGED", function() Skill:Refresh() end)
ns.On("TRADE_SKILL_LIST_UPDATE", function() Skill:Refresh() end)
ns.On("PLAYER_EQUIPMENT_CHANGED", function() C_Timer.After(0.2, function() Skill:Refresh() end) end)
ns.Listen("world", function() Skill:Refresh() end)

ns.Option({ key = "RefreshSkill", default = true, page = "general", kind = "toggle",
    label = L["Refresh profession data at login"] })
ns.Listen("world", function()
    if ns.Get("RefreshSkill") then C_Timer.After(2, function() Skill:Refresh() end) end
end)
