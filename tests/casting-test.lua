-- Double-click casting, the lure planner and the macro.
local W = dofile("tests/wow.lua")
W.Item(6256, "Fishing Pole", 2, 20, "INVTYPE_2HWEAPON")
W.Item(6530, "Nightcrawlers", 0, 0)
W.Item(45328, "Bloated Fish", 12, 0)
W.worn[16] = 6256
local ns = W.Start()
local Easy, button = ns.EasyCast, ReelCatchyCastButton
assert(button, "secure button created at login")

local function DoubleClick()
    W.Advance(2)
    W.Fire("GLOBAL_MOUSE_DOWN", "RightButton")
    W.Advance(0.15)
    W.Fire("GLOBAL_MOUSE_DOWN", "RightButton")
end
local function Release()
    button.scripts.PostClick(button, "LeftButton", false)
end

W.Fire("GLOBAL_MOUSE_DOWN", "RightButton")
assert(not W.override, "one click does nothing")
DoubleClick()
assert(W.override and W.override[1] == "BUTTON2")
assert(button.attributes.type == "spell" and button.attributes.spell == "Fishing")
Release()
assert(not W.override and Easy.firstLootPending)

-- conditions
ns.Set("CastModifier", "shift")
DoubleClick()
assert(not W.override, "modifier required")
ns.Set("CastModifier", "none")
W.worn[16] = nil
DoubleClick()
assert(not W.override, "needs a pole")
ns.Set("CastWithoutPole", true)
DoubleClick()
assert(W.override)
Release()
ns.Set("CastWithoutPole", false)
W.worn[16] = 6256
W.combat = true
DoubleClick()
assert(not W.override, "never in combat")
W.combat = false

-- lures: applied when skill is short, then the planner waits
ns.Set("EasyLures", true)
ns.Set("LureAlways", true)
W.bags = { 6530 }
DoubleClick()
assert(button.attributes.type == "item" and button.attributes.item == "item:6530", "lure first")
assert(button.attributes["target-slot"] == 16)
Release()
DoubleClick()
assert(not W.override, "wait while the lure lands")
W.Advance(9)
W.enchant = { enchantID = 5, remainingTimeMs = 60000 }
DoubleClick()
assert(button.attributes.type == "spell", "with a lure on, cast")
assert(select(3, ns.LureStatus:Get()) == "active")
Release()
W.enchant = nil

-- an unperformed action stays planned
W.Advance(20)
local first = ns.Planner:Next()
assert(first.id == 6530 and ns.Planner:Next().id == 6530)
ns.Set("EasyLures", false)

-- queued actions come first and are consumed one per click
ns.Planner:Queue({ kind = "toy", id = 1 })
ns.Planner:Queue({ kind = "toy", id = 2 })
DoubleClick() assert(button.attributes.toy == 1) Release()
DoubleClick() assert(button.attributes.toy == 2) Release()

-- macro
assert(next(W.macros) == nil, "no macro unless asked for")
ns.RunCommand("macro")
assert(W.macros.ReelCatchy:find("/stopcasting\n/cast Fishing", 1, true))
ns.Set("PreventRecast", true)
W.Advance(1)
assert(W.macros.ReelCatchy:find("[nochanneling]", 1, true))
W.key = "F"
ns.Set("EasyLures", true)
W.Fire("UPDATE_BINDINGS")
W.Advance(1)
assert(W.binding and W.binding[2] == "MACRO ReelCatchy")
assert(W.macros.ReelCatchy:find("/use item:6530\n/use 16", 1, true))
W.timers = {}
W.Fire("UPDATE_BINDINGS")
W.Advance(1)
assert(#W.timers == 0, "rebinding must not loop")

-- combat defers macro work
W.combat = true
assert(ns.Macro:Update(true) == false)
W.combat = false
W.Fire("PLAYER_REGEN_ENABLED")

-- an opened quest fish is looted but not recorded
W.Item(111, "Pearl", 7, 0)
W.Advance(120)
ns.Planner:Clear()
ns.EasyCast.firstLootPending = false
ns.Set("AutoOpen", true)
W.bags = { 45328 }
ns.Emit("catch", { id = 45328, quantity = 1, mapId = 1438, subKey = "x" })
W.Advance(2)
DoubleClick()
assert(button.attributes.item == "item:45328", "open the caught fish")
Release()
W.looted, W.loot = 0, { { 111, 1 } }
W.Fire("LOOT_READY") W.Fire("LOOT_CLOSED")
assert(W.looted == 1 and not (ns.Catches:Item(111)), "contents looted, not recorded")
ns.Set("AutoOpen", false)

-- bonus parsing
local P = ns.Tackle.ParseBonus
assert(P("Equip: Increased Fishing +20.", "Fishing") == 20)
assert(P("Fishing Lure (+75 Fishing Skill) (10 min)", "Fishing") == 75)
assert(P("+5 Fishing", "Fishing") == 5)
assert(P("+5 Stamina", "Fishing") == 0)

-- lure choice: smallest sufficient, else strongest
local list = { { id = 3, bonus = 100 }, { id = 2, bonus = 75 }, { id = 1, bonus = 25 } }
assert(ns.Tackle.ChooseLure(list, 60).id == 2)
assert(ns.Tackle.ChooseLure(list, 500).id == 3)
assert(ns.Tackle.ChooseLure(list, 10, true).id == 3)
assert(ns.Skill:CatchChance(50, 100) == 0.25 and ns.Skill:CatchChance(200, 100) == 1)

W.Check()
print("casting test: ok")
