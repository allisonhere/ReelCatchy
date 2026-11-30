-- Poles, fishing gear, bonus parsing and the lure inventory.
local _, ns = ...
local Api = ns.Api

local Tackle = {}
ns.Tackle = Tackle

local WEAPON_CLASS, POLE_SUBCLASS = 2, 20
local TEMP_POLE = 118381

function Tackle.IsPole(item)
    if not item then return false end
    local _, _, _, _, classID, subclassID = Api.ItemInfo(item)
    return classID == WEAPON_CLASS and subclassID == POLE_SUBCLASS
end

-- Slot and link of the equipped pole: main hand, or the fishing tool slot on newer clients.
function Tackle.EquippedPole()
    for _, slot in ipairs({ Api.MAINHAND, Api.FISHING_TOOL }) do
        local link = Api.WornLink(slot)
        if link and Tackle.IsPole(link) then return slot, link end
    end
end

function Tackle.HasPole()
    return Tackle.EquippedPole() ~= nil
end

-- Fishing bonus written on one tooltip line, e.g. "Equip: Increased Fishing +20." or
-- "Fishing Lure (+75 Fishing Skill)". skillName is the localised profession name.
function Tackle.ParseBonus(line, skillName)
    if not (line and skillName) then return 0 end
    local text = string.gsub(line, "|c%x%x%x%x%x%x%x%x", "")
    text = string.gsub(text, "|r", "")
    -- Use effects describe consumables, not worn bonuses.
    if ITEM_SPELL_TRIGGER_ONUSE and string.find(text, ITEM_SPELL_TRIGGER_ONUSE, 1, true) == 1 then return 0 end
    local name = string.gsub(skillName, "%p", "%%%0")
    local value = string.match(text, name .. "%s*%+(%d+)")
        or string.match(text, "%+(%d+)%s*" .. name)
        or string.match(text, name .. " [Ss]kill [Bb]y (%d+)")
    return tonumber(value) or 0
end

local bonusCache = {}
function Tackle.Bonus(link)
    if not link then return 0 end
    local key = string.match(link, "item:[%-%d:]+") or link
    if bonusCache[key] then return bonusCache[key] end
    local skillName = PROFESSIONS_FISHING or "Fishing"
    local total, lines = 0, Api.TooltipLines(key)
    for _, line in ipairs(lines) do total = total + Tackle.ParseBonus(line, skillName) end
    if #lines > 0 then bonusCache[key] = total end -- unknown items are retried
    return total
end

local EQUIP_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_HOLDABLE = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_TABARD = { 19 },
}

function Tackle.SlotsFor(link)
    local instant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not instant then return end
    local _, _, _, equipLoc = instant(link)
    return EQUIP_SLOTS[equipLoc or ""]
end

local function IsLureHat(id)
    for _, hat in ipairs(Tackle.HATS) do if hat.id == id then return true end end
    return false
end

-- Best fishing item per equipment slot among worn and carried gear.
-- Returns { [slot] = { link, bonus } }. Lure hats and the temporary pole are skipped.
function Tackle.BestGear()
    local best = {}
    local function Consider(link)
        local id = Api.ItemId(link)
        if not id or id == TEMP_POLE or IsLureHat(id) then return end
        local slots = Tackle.SlotsFor(link)
        if not slots then return end
        local bonus = Tackle.Bonus(link)
        local pole = Tackle.IsPole(link)
        if bonus <= 0 and not pole then return end
        local score = bonus + (pole and 1000 or 0)
        local target, lowest
        for _, slot in ipairs(slots) do
            local current = best[slot]
            if current and current.link == link then return end
            local held = current and current.score or -1
            if not lowest or held < lowest then target, lowest = slot, held end
        end
        if score > lowest then best[target] = { link = link, bonus = bonus, score = score } end
    end
    for slot = 1, 19 do
        local link = Api.WornLink(slot)
        if link then Consider(link) end
    end
    Api.EachBagItem(function(_, link) Consider(link) end)
    return best
end

-- Is the character dressed for fishing? "partial" accepts any single fishing item.
function Tackle.IsDressed(partial)
    if Tackle.HasPole() then return true end
    if not partial then return false end
    for slot = 1, 19 do
        local link = Api.WornLink(slot)
        if link and Tackle.Bonus(link) > 0 then return true end
    end
    return false
end

---------------------------------------------------------------- lures
-- bonus: skill added; need: fishing skill required to apply.
Tackle.LURES = {
    { id = 6529, bonus = 25, need = 1 },
    { id = 6530, bonus = 50, need = 50 },
    { id = 6811, bonus = 50, need = 50 },
    { id = 6532, bonus = 75, need = 100 },
    { id = 7307, bonus = 75, need = 100 },
    { id = 6533, bonus = 100, need = 100 },
    { id = 34861, bonus = 100, need = 100 },
    { id = 46006, bonus = 100, need = 100 },
    { id = 62673, bonus = 100, need = 100 },
    { id = 68049, bonus = 150, need = 250 },
}

Tackle.HATS = {
    { id = 33820, bonus = 75, need = 1 },
    { id = 88710, bonus = 150, need = 100 },
    { id = 118393, bonus = 200, need = 1 },
    { id = 118380, bonus = 200, need = 1 },
}

-- Usable lures in the bags, strongest first.
function Tackle.LureInventory(skill)
    skill = skill or ns.Skill:Current()
    local list = {}
    for _, lure in ipairs(Tackle.LURES) do
        if skill >= lure.need and Api.ItemCount(lure.id) > 0 then list[#list + 1] = lure end
    end
    table.sort(list, function(a, b) return a.bonus > b.bonus end)
    return list
end

-- The weakest lure that covers the shortfall, else the strongest; "best" forces the strongest.
function Tackle.ChooseLure(list, shortfall, best)
    local ready = {}
    for _, lure in ipairs(list) do
        if Api.ItemCooldown(lure.id) <= 0 then ready[#ready + 1] = lure end
    end
    if #ready == 0 then return nil end
    if not best then
        for i = #ready, 1, -1 do
            if ready[i].bonus >= shortfall then return ready[i] end
        end
    end
    return ready[1]
end

-- active, secondsRemaining for the temporary enchant on the equipped pole.
function Tackle.PoleEnchant()
    local slot = Tackle.EquippedPole()
    if not slot then return false end
    if C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo then
        local ok, info, remaining = pcall(C_PaperDollInfo.GetTemporaryEnchantmentInfo, slot)
        if not ok or not Api.Readable(info) then return false end
        if type(info) == "table" then
            if info.hasTempEnchant == false then return false end
            local ms = info.remainingTimeMs
            return info.hasTempEnchant or info.enchantID == nil or info.enchantID > 0,
                type(ms) == "number" and ms / 1000 or nil
        end
        return info and true or false, type(remaining) == "number" and remaining / 1000 or nil
    end
    if GetWeaponEnchantInfo and slot == Api.MAINHAND then
        local active, remaining = GetWeaponEnchantInfo()
        return active and true or false, remaining and remaining / 1000 or nil
    end
    return false
end
