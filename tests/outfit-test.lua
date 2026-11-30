-- Outfit editor: editing rules, checks, and swapping there and back.
local W = dofile("tests/wow.lua")
W.Item(6256, "Fishing Pole", 2, 20, "INVTYPE_2HWEAPON")
W.Item(19972, "Lucky Fishing Hat", 4, 1, "INVTYPE_HEAD")
W.items[19972].tooltip = "Equip: Increased Fishing +5."
W.Item(2000, "Sword", 2, 7, "INVTYPE_WEAPON")
W.Item(2001, "Shield", 4, 6, "INVTYPE_SHIELD")
W.Item(2002, "Helm", 4, 1, "INVTYPE_HEAD")
W.Item(89401, "Anglers Tabard", 4, 0, "INVTYPE_TABARD")
W.worn = { [1] = 2002, [16] = 2000, [17] = 2001 }
W.bags, W.bagSize = { [1] = 6256, [2] = 19972, [3] = 89401 }, 6
local ns = W.Start()
local O = ns.Outfit

assert(ns.Switcher:Current().key == "sets", "the gear manager is preferred")
ns.Window:Show("outfit_editor")
assert(O:Get(1) and O:Get(16), "opening suggests an outfit")
local skill, style = O:Points()
assert(skill == 5 and style == 10, skill .. "/" .. style) -- hat: bonus 5 plus themed 5

assert(not O:Set(1, W.Link(2000)), "wrong slot refused")
assert(not O:Set(17, W.Link(2001)), "two-handed pole blocks the off hand")
O:SetUse(1, false)
assert(O:Target()[1] == nil)
O:SetUse(1, true)

ns.Switcher:Choose("outfit")
assert(ns.Switcher:Switch())
W.Advance(5)
W.Check()
assert(W.worn[16] == 6256 and W.worn[17] == nil and W.worn[1] == 19972 and W.worn[19] == 89401)
assert(not W.cursor and not O:IsBusy())

assert(ns.Switcher:Switch())
W.Advance(5)
assert(W.worn[16] == 2000 and W.worn[17] == 2001 and W.worn[1] == 2002 and W.worn[19] == nil, "restored")
assert(O.Store().previous == nil)

-- refusals
W.cursor = 2002
local ok, why = O:Check() assert(not ok and why:find("cursor"))
W.cursor = nil
W.combat = true assert(not O:Check()) W.combat = false
local saved = W.bags
W.bags = {}
ns.Set("OutfitAnyPole", false)
ns.Set("OutfitTabard", false)
ok, why = O:Check() assert(not ok and why:find("cannot be found"), why)
W.bags = { [1] = 6256, [2] = 19972, [3] = 2002, [4] = 2002, [5] = 2002, [6] = 2002 }
ok, why = O:Check() assert(not ok and why:find("bag space"), tostring(why))
W.bags = saved

-- dragging an item onto a slot, then clicking it away
W.cursor = 2002
assert(O:Set(1, W.Link(2002)))
W.cursor = nil
O:Clear(1)
assert(not O:Get(1))

-- combat weapon swap
ns.Set("OutfitCombat", true)
O:Suggest()
assert(ns.Switcher:Switch()) W.Advance(5)
W.Fire("PLAYER_REGEN_DISABLED")
assert(W.worn[16] == 2000, "weapon back in combat")
W.Fire("PLAYER_REGEN_ENABLED") W.Advance(1)
assert(W.worn[16] == 6256, "pole back afterwards")

-- turning the editor off removes its switcher
ns.Set("UseOutfit", false)
assert(ns.Switcher:Current().key ~= "outfit")
W.Check()
print("outfit test: ok")
