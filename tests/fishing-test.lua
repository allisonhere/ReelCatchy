-- End to end: load every file, fish, and check what gets recorded.
local W = dofile("tests/wow.lua")
W.Item(6256, "Fishing Pole", 2, 20, "INVTYPE_2HWEAPON")
W.Item(6291, "Raw Brilliant Smallfish", 7, 8)
W.Item(6303, "Raw Slitherskin Mackerel", 7, 8)
W.Item(6717, "Gaffer Jack", 12, 0)
W.Item(6530, "Nightcrawlers", 0, 0)
W.Item(2000, "Old Sword", 2, 7, "INVTYPE_WEAPONMAINHAND")
W.worn[16] = 6256
local ns = W.Start()
W.Check()

-- loading must not start fishing
assert(not ns.Mode.on)

-- a cast starts fishing, overrides settings and records the catch
W.Cast({ { 6291, 1 } })
W.Check()
assert(ns.Mode.on, "casting starts fishing")
assert(W.cvars.autointeract == "0", "click-to-move off while fishing")
local map = ns.Catches:Map(1438)
assert(map and map.total == 1 and map.items[6291] == 1)
assert(ns.Catches:Name(6291) == "Raw Brilliant Smallfish")
assert(ns.Catches.ShortName("Raw Brilliant Smallfish") == "Brilliant Smallfish")
local s = ns.Stats:Peek()
assert(s.casts == 1 and s.catches == 1 and s.items[6291] == 1, "stats")
assert(ns.CatchMap:Summary(1438).total == 1)
assert(W.looted == 1, "auto loot")

-- quest fish are kept out of totals
W.Cast({ { 6717, 1 } })
assert(ns.Catches:Map(1438).total == 1 and ns.Catches:Map(1438).items[6717] == 1)

-- loot long after fishing is not fishing loot
W.Advance(60)
W.loot = { { 6303, 5 } }
W.Fire("LOOT_READY") W.Fire("LOOT_CLOSED")
assert(not ns.Catches:Map(1438).items[6303], "ordinary loot must be ignored")

-- chat and loot window report one item once, at the larger total
W.channel = { W.now, W.now + 20 }
W.Fire("UNIT_SPELLCAST_CHANNEL_START", "player")
W.Fire("CHAT_MSG_LOOT", "You receive loot: " .. W.Link(6303) .. "x3.")
W.channel = nil
W.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
W.loot = { { 6303, 3 } }
W.Fire("LOOT_READY") W.Fire("LOOT_CLOSED")
assert(ns.Stats:Peek().items[6303] == 3, "chat plus window must not double")

-- escaped fish and unlooted casts
local before = ns.Stats:Peek().misses
W.Advance(2)
W.Cast(nil)
W.Fire("UI_ERROR_MESSAGE", 1, ERR_FISH_ESCAPED)
assert(ns.Stats:Peek().misses == before + 1)
W.Advance(2)
W.Cast(nil)
W.Advance(2)
W.Cast({ { 6291, 1 } })
assert(ns.Stats:Peek().unlooted == 1)

-- walking away stops fishing and restores settings
assert(ns.Mode.on)
W.pos.x = W.pos.x + 25
ns.Mode:Check()
assert(not ns.Mode.on and W.cvars.autointeract == "1", "walk distance")

-- idling stops fishing
ns.Mode:Start()
W.Advance(61)
ns.Mode:Check()
assert(not ns.Mode.on, "idle limit")

-- sound boost applies and restores
ns.Set("SoundBoost", true)
ns.Mode:Start()
assert(W.cvars.Sound_MasterVolume == "1")
W.Fire("PLAYER_LOGOUT")
assert(W.cvars.Sound_MasterVolume == "0.4", "logout restores sound")

-- removing the pole stops fishing; putting it back starts it
ns.Mode:Start()
W.worn[16] = 2000
W.Fire("PLAYER_EQUIPMENT_CHANGED")
assert(not ns.Mode.on)
W.worn[16] = 6256
W.Fire("PLAYER_EQUIPMENT_CHANGED")
assert(ns.Mode.on, "gear starts fishing")

-- pools: a remembered school tooltip stores a pool and removes it from the watcher
GameTooltip.shown = true
GameTooltipTextLeft1 = { GetText = function() return "School of Fish" end }
ns.Pools:Remember("School of Fish")
W.Advance(2)
W.Cast({ { 6291, 2 } })
assert(#ns.Pools:List(1438) == 1 and ns.Pools:List(1438)[1].fish[6291] == 2)
local rows = ns.Watcher.FishRows(1438, "Starbreeze Pond")
for _, row in ipairs(rows) do
    if row.id == 6291 then assert(row.count == 2, "pool catches are subtracted: " .. row.count) end
end
GameTooltip.shown = false

-- the world position estimate: facing north moves the bobber north (smaller map y)
local x, y = ns.World.BobberPosition(1438)
assert(math.abs(x - 0.5) < 1e-9 and math.abs(y - 0.485) < 1e-9)

-- the repeat window runs from when a fishing loot window closes
W.channel = { W.now, W.now + 20 }
W.Fire("UNIT_SPELLCAST_CHANNEL_START", "player")
W.channel = nil
W.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
ns.EasyCast.firstLootPending = false
W.loot = {}
W.Fire("LOOT_READY")
W.Advance(10)
W.Fire("LOOT_CLOSED")
W.Advance(2)
assert(ns.Loot:IsFishing(W.now), "loot window close restarts the repeat window")

W.Check()
print("fishing test: ok")
