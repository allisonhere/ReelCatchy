-- Importing the previous version's saved data. The fixture follows the layout of files
-- written by the game.
local W = dofile("tests/wow.lua")
Catchy_Info = {
    Fishies = { [6291] = { enUS = "Raw Brilliant Smallfish", texture = 133894, quality = 1 },
        [6718] = { enUS = "Electropeller", texture = 134065, quality = 1, quest = true, canopen = false } },
    SubZones = { [1439000] = 2, [1439004] = "Auberdine" },
    FishingHoles = { [1439004] = { [6291] = 7, [6718] = 2 } },
    FishingSkill = { [1439004] = 0 },
    FishSchools = { [1439] = { { x = 0.3, y = 0.4, count = 3, fish = { [6291] = 3 }, sidx = 1439004,
        firstSeen = 1700000000 - 100, lastSeen = 1700000000, lastFish = 1700000000, kind = 0 } } },
    CatchSpots = { [1439] = { [60081] = { x = 0.3, y = 0.4, n = 4, last = 5, first = 1, fish = { [6291] = 4 } } } },
    HiddenFishies = {},
}
Catchy_Player = {
    Stats = {
        lifetime = { casts = 10, catches = 6, unresolved = 4, hookTotal = 90, hookCount = 6,
            perFish = { [6291] = 6 }, zones = { [1439] = { casts = 10, catches = 6, name = "Darkshore" } } },
        daily = { ["2026-11-20"] = { casts = 10, catches = 6, misses = 0 } },
        sessions = { { casts = 3, catches = 2, best = 8, startWall = 100, lastActivity = 200, outcomes = { 1, 0 } } },
        session = { casts = 1, catches = 1, best = 1, streak = 1, startWall = W.clock - 10,
            lastActivity = W.clock, outcomes = { 1 }, catchTimes = { W.clock } },
        pos = { point = "LEFT", relPoint = "LEFT", x = 139, y = -73 },
    },
    Settings = { TotalTimeFishing = 5000, WatchDashboard = true, EasyLures = true, CastTimerStyle = "solid",
        CastTimerPosition = "above", OutfitManager = "Equipment Manager", FlyingCast = true },
    FishingMarker = "FishingIconHook",
    MinimapData = { minimapPos = 100, hide = false },
    WatcherLocation = { solo_point = "BOTTOMLEFT", solo_x = 200, solo_y = 215, solo_scale = 1.2,
        grp_point = "CENTER", grp_x = -4, grp_y = 2, grp_scale = 1 },
}
Catchy_Outfits = { Outfit = {} }
local original = Catchy_Info.FishingHoles[1439004]

local ns = W.Start()
W.Check()
local map = ns.Catches:Map(1439)
assert(map.total == 7, "quest items stay out of totals")
assert(map.subs.Auberdine.items[6291] == 7 and map.subs.Auberdine.items[6718] == 2)
assert(ns.Catches:Name(6291) == "Raw Brilliant Smallfish" and ns.Catches:Item(6718).quest)
assert(#ns.Pools:List(1439) == 1 or #ns.Pools:List(1439) == 0) -- old pools may expire at login
assert(ns.Pools:SubzoneCounts(1439, "Auberdine")[6291] == 3)
assert(ns.CatchMap:Summary(1439).total == 4)
assert(Catchy_Info.FishingHoles[1439004] == original and original[6291] == 7, "old data untouched")

local stats = ns.char.stats
assert(stats.lifetime.catches == 6 and stats.lifetime.unlooted == 4 and stats.lifetime.best == 8)
assert(stats.days["2026-11-20"].casts == 10 and #stats.history == 1 and stats.history[1].outcomes[2] == false)
assert(ns.Stats:Peek().catches == 1)
assert(ns.Get("Dashboard") and ns.Get("EasyLures") and ns.Get("TimerStyle") == "mono")
assert(ns.Get("TimerPosition") == "above" and ns.Get("CastFlying"))
assert(ns.char.switcher == "equipment" and ns.char.fishingSeconds >= 5000)
assert(ns.account.minimapAngle == 100)
assert(ns.char.watcher.solo.scale == 1.2 and ns.char.watcher.raid.point[3] == -4)

-- running again changes nothing
ns.Import.Run()
assert(ns.Catches:Map(1439).total == 7)

-- a later catch under an area key adopts the imported subzone
ns.Catches:Record({ id = 6291, quantity = 1, mapId = 1439, subKey = "area:442", subName = "Auberdine" })
local subs = ns.Catches:Map(1439).subs
assert(not subs.Auberdine and subs["area:442"].items[6291] == 8 and subs["area:442"].total == 8)
assert(ns.Pools:SubzoneCounts(1439, "area:442")[6291] == 3)
W.Check()
print("import test: ok")
