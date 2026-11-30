-- Gear manager: set storage, status, equip, the fishing swap and the paperdoll page.
local W = dofile("tests/wow.lua")
W.Item(1001, "Test Pole", 2, 20, "INVTYPE_2HWEAPON")
W.Item(2002, "Test Hat", 4, 1, "INVTYPE_HEAD")
W.Item(3003, "Plain Helm", 4, 1, "INVTYPE_HEAD")
W.items[1001].tooltip, W.items[2002].tooltip = "Fishing +5", "Fishing +5"
local ns = W.Start()
local Gear = ns.Gear
Gear.STYLE[2002] = 5

-- build a fishing set from what is worn
W.worn[16], W.worn[1] = 1001, 2002
assert(Gear:Create("Fishing", true) == "Fishing")
assert(Gear:Count("Fishing") == 2, "saved the wrong number of slots")
assert(not Gear:Create("Fishing"), "duplicate names must be refused")
assert(not Gear:Create("  "), "blank names must be refused")
local skill, style = Gear:Points("Fishing")
assert(skill == 10 and style == 10 + 5, "points should sum over items")

-- change gear: head is replaced, the fishing hat is now in the bags
W.worn[1] = (3003)
W.bags = { 2002 }
local states, totals = Gear:Status("Fishing")
assert(states.MainHandSlot == "worn" and states.HeadSlot == "bag", "status mismatch")
assert(totals.worn == 1 and totals.bag == 1 and totals.missing == 0)

-- swap on, then back
assert(Gear.Switch() == true, "first switch should put the set on")
assert(W.worn[1] == (2002), "hat was not equipped")
assert(Gear:IsWorn("Fishing"))
W.bags = { 3003 }
assert(Gear.Switch() == false, "second switch should restore")
assert(W.worn[1] == (3003), "old head piece was not restored")

-- an off-hand item displaced by a two-handed pole comes back
W.worn[16], W.worn[17], W.worn[1] = 4001, 4002, 3003
W.Item(4001, "Dagger", 2, 15, "INVTYPE_WEAPON")
W.Item(4002, "Shield", 4, 6, "INVTYPE_SHIELD")
W.bags = { 1001, 2002 }
assert(Gear.Switch() == true)
W.worn[17] = nil -- the client removes it
W.bags = { 4001, 4002, 3003 }
assert(Gear.Switch() == false and W.worn[16] == 4001 and W.worn[17] == 4002, "off hand restored")
W.worn[16], W.worn[17], W.bags = 1001, nil, {}

-- combat blocks swaps
W.combat = true
local changed, err = Gear:Equip("Fishing")
assert(changed == nil and err, "combat must block equipping")
W.combat = false

-- a missing item is reported, not equipped
W.bags = {}
W.worn[1] = (3003)
local _, t2 = Gear:Status("Fishing")
assert(t2.missing == 1)

-- slot edits and deletion
Gear:SetSlot("Fishing", "HeadSlot", nil)
assert(Gear:Count("Fishing") == 1)
assert(Gear:Delete("Fishing") and #Gear:List() == 0)

-- the paperdoll page builds and refreshes with and without a set
ns.Window:Show("outfits")
Gear:Create("Travel", true)
ns.Window:Refresh()
W.Check()
print("gear test: ok")
