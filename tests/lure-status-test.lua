-- The passive lure status line.
local W = dofile("tests/wow.lua")
W.Item(6256, "Fishing Pole", 2, 20, "INVTYPE_2HWEAPON")
W.Item(6533, "Aquadynamic Fish Attractor", 0, 0)
W.worn[16], W.bags, W.skill = 6256, { 6533 }, 145
local ns = W.Start()
ns.Set("EasyLures", true)
local function expect(labelPart, detailPart)
    local label, detail = ns.LureStatus:Get()
    assert(label:find(labelPart, 1, true), "unexpected label: " .. label)
    assert(detail:find(detailPart, 1, true), "unexpected detail: " .. detail)
end
ns.World.MapId = function() return 1446 end -- skill 300 water
expect("No lure active", "next double-click")
ns.Set("EasyCast", false) expect("No lure active", "double-click casting") ns.Set("EasyCast", true)
IsMounted = function() return true end
expect("No lure active", "Dismount")
ns.Set("CastMounted", true)
IsFlying = function() return true end
expect("No lure active", "Land")
IsMounted, IsFlying = function() return false end, function() return false end
W.enchant = { enchantID = 5, remainingTimeMs = 65000 }
expect("Pole lure  1:05", "Auto-lure on")
ns.Set("EasyLures", false) expect("Pole lure  1:05", "Auto-lure off")
W.enchant = nil
expect("No lure active", "Auto-lure off")
ns.Set("EasyLures", true)
ns.Planner:LureApplied() expect("Applying lure", "finish")
ns.Planner:ClearLure()
W.bags = {} expect("No lure active", "No usable lures")
ns.World.MapId = function() return 1438 end
expect("No lure active", "sufficient")
ns.Set("LureAlways", true) expect("No lure active", "No usable lures")
W.combat = true expect("No lure active", "paused during combat") W.combat = false
W.worn[16] = nil expect("No fishing pole", "Equip a pole")
ns.Tackle.HasPole = function() error("restricted") end
expect("Lure status unavailable", "Waiting for readable")
W.Check()
print("lure status test: ok")
