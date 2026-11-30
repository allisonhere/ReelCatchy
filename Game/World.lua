-- Maps, subzones, positions and distances.
local _, ns = ...

local World = {}
ns.World = World

function World.MapId()
    return C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
end

function World.MapName(mapId)
    local info = C_Map and C_Map.GetMapInfo and mapId and C_Map.GetMapInfo(mapId)
    return info and info.name or string.format(ns.L["Map %s"], tostring(mapId))
end

-- Position of the player on a map as fractions 0..1, or nil (instances hide it).
function World.MapPosition(mapId)
    if not (mapId and C_Map and C_Map.GetPlayerMapPosition) then return end
    local position = C_Map.GetPlayerMapPosition(mapId, "player")
    if not position then return end
    local x, y = position:GetXY()
    if not x or (x == 0 and y == 0) then return end
    return x, y
end

-- World coordinates in yards: x (north), y (west), instance.
function World.PlayerYards()
    if not UnitPosition then return end
    local x, y, _, instance = UnitPosition("player")
    if x and ns.Api.Readable(x) then return x, y, instance end
end

function World.YardsFromMap(mapId, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return end
    local instance, position = C_Map.GetWorldPosFromMapPos(mapId, CreateVector2D(x, y))
    if not position then return end
    local wx, wy = position:GetXY()
    return wx, wy, instance
end

function World.MapFromYards(instance, wx, wy, mapId)
    if not (C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return end
    local _, position = C_Map.GetMapPosFromWorldPos(instance, CreateVector2D(wx, wy), mapId)
    if position then return position:GetXY() end
end

-- Width and height of a map in yards.
local sizes = {}
function World.MapSize(mapId)
    local size = sizes[mapId]
    if size then return size[1], size[2] end
    local x0, y0 = World.YardsFromMap(mapId, 0, 0)
    local x1, y1 = World.YardsFromMap(mapId, 1, 1)
    if not (x0 and x1) then return end
    local width, height = math.abs(y1 - y0), math.abs(x1 - x0)
    if width <= 0 or height <= 0 then return end
    sizes[mapId] = { width, height }
    return width, height
end

World.BOBBER_YARDS = 15

-- Estimated bobber position: ahead of the player in the facing direction.
-- Facing 0 is north and grows counter-clockwise; map x grows east and y grows south.
function World.BobberPosition(mapId)
    local x, y = World.MapPosition(mapId)
    if not x then return end
    local facing = GetPlayerFacing and GetPlayerFacing()
    local width, height = World.MapSize(mapId)
    if facing and width then
        x = x - math.sin(facing) * World.BOBBER_YARDS / width
        y = y - math.cos(facing) * World.BOBBER_YARDS / height
    end
    if x < 0 or x > 1 or y < 0 or y > 1 then return end
    return x, y
end

-- A locale-independent key for the current subzone when the client can name its area
-- ID, otherwise the displayed name. Returns key, displayed name.
function World.Subzone(mapId)
    local name = GetSubZoneText and GetSubZoneText() or ""
    if name == "" then name = (GetRealZoneText and GetRealZoneText()) or World.MapName(mapId) end
    local explore = C_MapExplorationInfo
    local x, y = World.MapPosition(mapId)
    if x and explore and explore.GetExploredAreaIDsAtPosition and CreateVector2D then
        local areas = explore.GetExploredAreaIDsAtPosition(mapId, CreateVector2D(x, y))
        for _, areaId in ipairs(areas or {}) do
            if C_Map.GetAreaInfo(areaId) == name then return "area:" .. areaId, name end
        end
    end
    return name, name
end

function World.SubzoneName(key, stored)
    local areaId = tonumber(string.match(key, "^area:(%d+)$"))
    local name = areaId and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(areaId)
    local locale = GetLocale and GetLocale() or "enUS"
    return name or (stored and (stored[locale] or stored.enUS or select(2, next(stored)))) or key
end
