-- Every page, HUD, command and option builds without errors.
local W = dofile("tests/wow.lua")
W.Item(6256, "Fishing Pole", 2, 20, "INVTYPE_2HWEAPON")
W.Item(19972, "Lucky Fishing Hat", 4, 1, "INVTYPE_HEAD")
W.items[19972].tooltip = "Equip: Increased Fishing +5."
W.Item(6291, "Raw Brilliant Smallfish", 7, 8)
W.worn[16] = 6256
W.bags = { 19972 }
local ns = W.Start()
W.Cast({ { 6291, 2 } })

for _, def in ipairs(ns.Window:Pages()) do
    ns.Window:Show(def.key)
    assert(def.page and def.page.signature, "page failed: " .. def.key)
    ns.Window:Refresh()
    W.Check()
end
ns.Window:Toggle(ns.Window:Current())
assert(not ns.Window:IsShown(), "toggling the current page closes it")
ns.RunCommand("")
assert(ns.Window:IsShown())

-- every option can be changed and restored
local samples = { toggle = function(d) return not d.default end, slider = function(d) return d.min end,
    choice = function(d) local c = type(d.choices) == "function" and d.choices() or d.choices return c[#c][1] end,
    text = function() return "x" end, multi = function() return { a = true } end }
for _, def in ipairs(ns.Options.list) do
    if samples[def.kind] then
        ns.Set(def.key, samples[def.kind](def))
        W.Update(1)
        ns.Set(def.key, def.default)
        W.Advance(1)
        W.Check()
    end
end
assert(next(ReelCatchyCharDB.options) == nil, "defaults are not stored")

-- watcher, timer styles and dashboard while fishing
ns.Set("WatchTime", true) ns.Set("WatchZoneSkill", true) ns.Set("Dashboard", true)
for _, style in ipairs({ "watch", "segments", "mono", "number" }) do
    ns.Set("TimerStyle", style)
    W.channel = { W.now, W.now + 20 }
    W.Fire("UNIT_SPELLCAST_CHANNEL_START", "player")
    W.Advance(1) W.Update(1)
    W.channel = nil
    W.Fire("UNIT_SPELLCAST_CHANNEL_STOP", "player")
end
assert(ReelCatchyWatcher:IsShown() and ReelCatchyDashboard:IsShown())
assert(#ns.Watcher:Lines() >= 4)

-- locations tree in all views
for _, view in ipairs({ "zones", "subzones", "fish" }) do
    local tree = ns.Locations.Tree(view)
    assert(#tree == 1, view)
    local open = {}
    open[tree[1].key] = true
    assert(#ns.Locations.Flatten(tree, open) == 2, view)
end
ns.Window:Show("locations")

-- gear: suggest a set, swap on and off
ns.Window:Show("outfits")
assert(ns.Switcher:Current().key == "sets")
assert(ns.Gear:Suggest("Fishing"))
assert(ns.Gear:Count("Fishing") == 2)
assert(ns.Switcher:Switch() and W.worn[1] == 19972)

-- journal data
assert(#ns.Journal.Days() == 14 and ns.Journal.Days()[14].casts >= 1)
ns.RunCommand("journal")

for _, command in ipairs({ "help", "fishing", "fishing stop", "update", "update force", "reset session",
    "watcher reset", "pools", "pools fresh", "pools clear", "radar", "stats", "stats reset", "switch",
    "macro", "spots", "settingscheck", "bogus", "reset", "fishing sideways" }) do
    ns.RunCommand(command)
    W.Advance(1)
    W.Check()
end

-- binding entry points, minimap, toast, contest, catch map
ReelCatchy_Key("settings") ReelCatchy_Key("locations") ReelCatchy_Fish()
ReelCatchyMinimapButton.scripts.OnClick(ReelCatchyMinimapButton, "LeftButton")
ReelCatchyMinimapButton.scripts.OnEnter(ReelCatchyMinimapButton)
ns.Kit.Toast("Quest fish caught", 6291, "1 / 3")
ns.Set("Contest", true) ns.Contest:Update()
local a, left = ns.Contest.Phase(100, 200) assert(a == "before" and left == 100)
assert(ns.Contest.Phase(200, 200) == "running" and ns.Contest.Phase(200 + 7200, 200) == nil)
ns.CatchMapView:Open(1438)
W.Update(1)
ns.MapPins:RefreshRadar()
local px, py = ns.MapPins.RadarOffset(0, 300, nil, 150, 70)
assert(px == 0 and py == 70, "radar clamps to the edge")
ns.Catches:ResetAll()
assert(#ns.Locations.Tree("zones") == 0)
W.Advance(40)
W.Check()
print("ui test: ok")
