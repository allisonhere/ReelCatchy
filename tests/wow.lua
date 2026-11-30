-- A small imitation of the client, enough to load the whole addon and drive it.
-- Unknown widget methods stay nil on purpose, so a misspelt call fails the test.
local W = { now = 1000, clock = 1700000000, timers = {}, errors = {}, chat = {}, frames = {} }

local NOOP = [[SetColorTexture SetDesaturated
SetBlendMode SetDrawLayer SetGradient SetFont SetTextColor SetJustifyH SetWordWrap SetFrameStrata
SetFrameLevel SetClampedToScreen SetMovable EnableMouse EnableMouseWheel RegisterForDrag RegisterForClicks
StartMoving StopMovingOrSizing SetAutoFocus SetTextInsets ClearFocus SetFocus SetMaxLetters
SetOrientation SetValueStep SetObeyStepOnDrag SetThumbTexture SetMinMaxValues SetScrollChild
SetEnabled SetSwipeTexture SetSwipeColor SetDrawEdge SetDrawBling SetHideCountdownNumbers SetCooldown
SetUnit TryOn SetOwner SetHyperlink AddLine AddDoubleLine SetFromAlpha SetToAlpha SetDuration SetSmoothing SetLooping
Play Stop AddMessage]]
local methods = {}
for name in NOOP:gmatch("%S+") do methods[name] = function() end end

function methods:SetScript(name, fn) self.scripts[name] = fn end
function methods:GetScript(name) return self.scripts[name] end
function methods:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = old and function(...) old(...) fn(...) end or fn
end
function methods:RegisterEvent(event) self.events[event] = true end
methods.RegisterUnitEvent = methods.RegisterEvent
function methods:Show()
    if not self.shown then
        self.shown = true
        if self.scripts.OnShow then self.scripts.OnShow(self) end
    end
end
function methods:Hide()
    if self.shown then
        self.shown = false
        if self.scripts.OnHide then self.scripts.OnHide(self) end
    end
end
function methods:SetShown(show) if show then self:Show() else self:Hide() end end
function methods:IsShown() return self.shown end
function methods:IsVisible()
    local f = self
    while f do
        if not f.shown then return false end
        f = f.parent
    end
    return true
end
function methods:IsForbidden() return false end
function methods:SetAlpha(a) self.alpha = a end
function methods:GetAlpha() return self.alpha or 1 end
function methods:SetVertexColor(r, g, b, a) self.color = { r, g, b, a } end
function methods:GetVertexColor() return unpack(self.color or { 1, 1, 1, 1 }) end
function methods:SetTexCoord(...) self.coords = { ... } end
function methods:GetTexCoord() return unpack(self.coords or {}) end
function methods:SetAllPoints() self.points = { { "ALL" } } end
function methods:IsMouseOver() return false end
function methods:SetParent(p) self.parent = p end
function methods:GetParent() return self.parent end
function methods:SetSize(w, h) self.width, self.height = w, h end
function methods:SetWidth(w) self.width = w end
function methods:SetHeight(h) self.height = h end
function methods:GetWidth() return self.width or 100 end
function methods:GetHeight() return self.height or 100 end
function methods:GetFrameLevel() return 1 end
function methods:SetScale(s) self.scale = s end
function methods:GetScale() return self.scale or 1 end
function methods:GetEffectiveScale() return 1 end
function methods:GetCenter() return 0, 0 end
function methods:SetPoint(...) self.points[#self.points + 1] = { ... } end
function methods:ClearAllPoints() self.points = {} end
function methods:GetPoint()
    local p = self.points[1] or { "CENTER" }
    return p[1], nil, p[1], 0, 0
end
function methods:SetText(t) self.text = tostring(t) end
function methods:SetTexture(t) self.texture = t end
function methods:GetText() return self.text or "" end
function methods:GetStringWidth() return #(self.text or "") * 6 end
function methods:GetTexture() return self.texture end
function methods:SetValue(v) self.value = v; if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end end
function methods:SetVerticalScroll(v) self.scroll = v end
function methods:GetVerticalScroll() return self.scroll or 0 end
function methods:SetAttribute(k, v) self.attributes[k] = v end
function methods:GetAttribute(k) return self.attributes[k] end
function methods:GetName() return self.name end

local function Widget(name, parent)
    local w = setmetatable({ scripts = {}, events = {}, points = {}, attributes = {}, shown = true,
        parent = parent, name = name }, { __index = methods })
    return w
end
function methods:CreateTexture() return Widget(nil, self) end
function methods:CreateFontString() return Widget(nil, self) end
function methods:CreateAnimationGroup() return Widget(nil, self) end
function methods:CreateAnimation() return Widget(nil, self) end

function CreateFrame(_, name, parent)
    local frame = Widget(name, parent)
    W.frames[#W.frames + 1] = frame
    if name then _G[name] = frame end
    return frame
end

UIParent, WorldFrame = Widget("UIParent"), Widget("WorldFrame")
Minimap = Widget("Minimap", UIParent)
GameTooltip = Widget("GameTooltip", UIParent)
GameTooltip.shown = false
UIErrorsFrame = Widget()
DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) W.chat[#W.chat + 1] = text end }
UISpecialFrames, SlashCmdList = {}, {}

---------------------------------------------------------------- client state
W.worn, W.bags, W.items, W.cvars, W.buffs, W.loot = {}, {}, {}, { autointeract = "1",
    Sound_MasterVolume = "0.4" }, {}, {}
W.pos = { x = 100, y = 100, map = { 0.5, 0.5 } }

function W.Item(id, name, class, sub, equip)
    W.items[id] = { name = name, class = class or 0, sub = sub or 0, equip = equip }
end
function W.Link(id) return "|cffffffff|Hitem:" .. id .. "::::::::|h[" .. (W.items[id] and W.items[id].name or id) .. "]|h|r" end

function GetTime() return W.now end
function time(t) if t then return os.time(t) end return W.clock end
function date(format, stamp) return os.date(format, stamp or W.clock) end
function GetLocale() return "enUS" end
function geterrorhandler() return function(m) W.errors[#W.errors + 1] = tostring(m) end end
function InCombatLockdown() return W.combat == true end
C_Timer = { After = function(delay, fn) W.timers[#W.timers + 1] = { at = W.now + delay, fn = fn } end }
C_AddOns = { GetAddOnMetadata = function() return "2.0.0" end, IsAddOnLoaded = function() return false end }

local function Info(item)
    local id = type(item) == "number" and item or tonumber(tostring(item):match("item:(%d+)"))
    return id, W.items[id]
end
C_Item = {
    GetItemInfo = function(item)
        local id, d = Info(item)
        if d then return d.name, W.Link(id), 1, 0, 0, "", "", 1, d.equip, 134400, 0, d.class, d.sub end
    end,
    GetItemInfoInstant = function(item)
        local id, d = Info(item)
        if d then return id, "", "", d.equip, 134400, d.class, d.sub end
    end,
    GetItemCount = function(id)
        local n = 0
        for _, other in pairs(W.bags) do if other == id then n = n + 1 end end
        return n
    end,
    EquipItemByName = function(link, slot) W.worn[slot] = Info(link) end,
}
NUM_BAG_SLOTS = 0
W.bagSize = 0
C_Container = {
    GetContainerNumSlots = function()
        local last = W.bagSize
        for slot in pairs(W.bags) do last = math.max(last, slot) end
        return last
    end,
    GetContainerItemLink = function(_, slot) return W.bags[slot] and W.Link(W.bags[slot]) end,
    GetItemCooldown = function() return 0, 0 end,
    PickupContainerItem = function(_, slot) W.cursor, W.bags[slot] = W.bags[slot], W.cursor end,
}
function PickupInventoryItem(slot) W.cursor, W.worn[slot] = W.worn[slot], W.cursor end
function CursorHasItem() return W.cursor ~= nil end
function ClearCursor() W.cursor = nil end
function GetCursorInfo() if W.cursor then return "item", W.cursor, W.Link(W.cursor) end end
function GetInventoryItemLink(_, slot) return W.worn[slot] and W.Link(W.worn[slot]) end
function GetInventoryItemTexture() return 134400 end
local SLOTS = { "HeadSlot", "NeckSlot", "ShoulderSlot", "ShirtSlot", "ChestSlot", "WaistSlot", "LegsSlot",
    "FeetSlot", "WristSlot", "HandsSlot", "Finger0Slot", "Finger1Slot", "Trinket0Slot", "Trinket1Slot",
    "BackSlot", "MainHandSlot", "SecondaryHandSlot", "RangedSlot", "TabardSlot" }
function GetInventorySlotInfo(name) for i, n in ipairs(SLOTS) do if n == name then return i end end end
C_TooltipInfo = { GetHyperlink = function(link)
    local _, d = Info(link)
    return { lines = { { leftText = d and d.tooltip or "" } } }
end }
PROFESSIONS_FISHING = "Fishing"
C_Spell = { GetSpellName = function(id) return id == 7620 and "Fishing" or ("Spell " .. id) end }
C_UnitAuras = { GetPlayerAuraBySpellID = function(id) return W.buffs[id] end }
C_SkillInfo = { GetSkillLineInfoByID = function() return { rank = W.skill or 100, modifier = 0, tempPoints = 0, maxRank = 150 } end }
C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function() return W.enchant end }
function UnitChannelInfo()
    if W.channel then return "Fishing", "Fishing", 1, W.channel[1] * 1000, W.channel[2] * 1000, false, false, 7620 end
end
function UnitCastingInfo() end
function UnitPosition() return W.pos.x, W.pos.y, 0, 0 end
function GetPlayerFacing() return 0 end
function CreateVector2D(x, y) return { x = x, y = y, GetXY = function(s) return s.x, s.y end } end
C_Map = {
    GetBestMapForUnit = function() return 1438 end,
    GetMapInfo = function(id) return { name = "Zone " .. id, parentMapID = 0 } end,
    GetPlayerMapPosition = function() return CreateVector2D(W.pos.map[1], W.pos.map[2]) end,
    GetWorldPosFromMapPos = function(_, p) return 0, CreateVector2D(-p.y * 1000, -p.x * 1000) end,
    GetMapPosFromWorldPos = function(_, p, id) return id, CreateVector2D(-p.y / 1000, -p.x / 1000) end,
}
function GetSubZoneText() return W.subzone or "Starbreeze Pond" end
C_CVar = { GetCVar = function(n) return W.cvars[n] end, SetCVar = function(n, v) W.cvars[n] = v end }
function GetCVarBool() return false end
function IsModifiedClick() return false end
function IsShiftKeyDown() return false end
function IsControlKeyDown() return false end
function IsAltKeyDown() return false end
function GetCursorPosition() return 0, 0 end
function IsMounted() return false end
function IsFlying() return false end
function IsMouselooking() return false end
function GetMouseFoci() return {} end
function SetOverrideBindingClick(_, _, key, target) W.override = { key, target } end
function SetOverrideBinding(_, _, key, command) W.binding = { key, command } end
function ClearOverrideBindings() W.override = nil end
function GetBindingKey() return W.key end
W.macros = {}
function GetMacroIndexByName(n) return W.macros[n] and 1 or 0 end
function CreateMacro(n, _, body) W.macros[n] = body end
function EditMacro(n, _, _, body) W.macros[n] = body end
function GetNumMacros() return 0, 0 end
function GetNumLootItems() return #W.loot end
function GetLootSlotLink(i) return W.Link(W.loot[i][1]) end
function GetLootSlotInfo(i) local id, n = W.loot[i][1], W.loot[i][2]; return 134400, W.items[id].name, n, nil, 1 end
function LootSlot() W.looted = (W.looted or 0) + 1 end
function GetMoney() return W.money or 0 end
LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s.", "You receive loot: %sx%d."
LOOT_ITEM_PUSHED_SELF, LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %s.", "You receive item: %sx%d."
ERR_FISH_ESCAPED = "Your fish got away!"

---------------------------------------------------------------- driving the addon
-- Run timers that fall due within the next `seconds`.
function W.Advance(seconds)
    local target = W.now + seconds
    while true do
        local best
        for i, t in ipairs(W.timers) do
            if t.at <= target and (not best or t.at < W.timers[best].at) then best = i end
        end
        if not best then break end
        local t = table.remove(W.timers, best)
        local step = math.max(0, t.at - W.now)
        W.now, W.clock = W.now + step, W.clock + step
        t.fn()
    end
    W.clock = W.clock + (target - W.now)
    W.now = target
end

-- Run every shown frame's OnUpdate once.
function W.Update(delta)
    for _, frame in ipairs(W.frames) do
        if frame.scripts.OnUpdate and frame:IsVisible() then frame.scripts.OnUpdate(frame, delta) end
    end
end

function W.Fire(event, ...)
    for _, frame in ipairs(W.frames) do
        if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end

function W.Load()
    local ns = {}
    for line in io.lines("Catchy.toc") do
        local file = line:match("^([^#%s].-%.lua)%s*$")
        if file then
            local chunk = assert(loadfile((file:gsub("\\", "/"))))
            chunk("Catchy", ns)
        end
    end
    return ns
end

function W.Start()
    local ns = W.Load()
    W.Fire("ADDON_LOADED", "Catchy")
    W.Fire("PLAYER_LOGIN")
    W.Fire("PLAYER_ENTERING_WORLD")
    W.Advance(5)
    return ns
end

function W.Check()
    assert(#W.errors == 0, "addon errors:\n" .. table.concat(W.errors, "\n"))
end

-- A full cast: channel, bobber click, loot window.
function W.Cast(loot, bite)
    W.channel = { W.now, W.now + 20 }
    W.Fire("UNIT_SPELLCAST_CHANNEL_START", "player")
    W.Advance(bite or 5)
    W.channel = nil
    W.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
    if loot then
        W.loot = loot
        W.Fire("LOOT_READY")
        W.Fire("LOOT_OPENED")
        W.Fire("LOOT_CLOSED")
    end
    W.Advance(1)
end

return W
