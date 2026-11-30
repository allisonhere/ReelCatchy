-- Pool pins on the world map and a pool radar on the minimap.
local _, ns = ...
local L, World, Pools = ns.L, ns.World, ns.Pools

local Pins = {}
ns.MapPins = Pins

local MAX_MAP, MAX_RADAR, RANGE = 150, 30, 250
local FRESH, RECENT = 600, 1800
local ICON = "Interface\\Icons\\Trade_Fishing"

function Pins.Tint(age)
    if age and age <= FRESH then return 0.35, 1, 0.45 end
    if age and age <= RECENT then return 1, 0.75, 0.25 end
    return 0.6, 0.6, 0.6
end

local function Tooltip(pin)
    local pool = pin.pool
    if not pool then return end
    GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
    GameTooltip:AddLine(pool.kind or L["Fishing pool"], 0.42, 0.87, 0.76)
    local fish = {}
    for id, count in pairs(pool.fish) do fish[#fish + 1] = { id = id, count = count } end
    table.sort(fish, function(a, b) return a.count > b.count end)
    for i = 1, math.min(6, #fish) do
        GameTooltip:AddDoubleLine(ns.Catches:Name(fish[i].id), "x" .. fish[i].count, 1, 1, 1, 1, 0.82, 0.36)
    end
    if ns.Get("PoolShowAge") and pool.seen then
        GameTooltip:AddLine(string.format(L["Seen %d min ago"], math.floor((time() - pool.seen) / 60)), 0.7, 0.75, 0.72)
    end
    GameTooltip:AddLine(string.format(L["Seen %d times"], pool.sightings or pool.catches), 0.7, 0.75, 0.72)
    GameTooltip:AddLine(string.format("%.1f, %.1f", pin.x * 100, pin.y * 100), 0.7, 0.75, 0.72)
    GameTooltip:Show()
end

local function NewPin(parent, size)
    local pin = CreateFrame("Frame", nil, parent)
    pin:SetSize(size, size)
    pin:EnableMouse(true)
    pin.icon = pin:CreateTexture(nil, "OVERLAY")
    pin.icon:SetAllPoints()
    pin.icon:SetTexture(ICON)
    pin:SetScript("OnEnter", Tooltip)
    pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return pin
end

-- Pools that fall on the viewed map: { pool, x, y }.
function Pins.OnMap(viewMap)
    local list, now = {}, time()
    local freshOnly = ns.Get("PoolFreshOnly")
    for mapId, pools in pairs(ns.Branch("account", "pools")) do
        for _, pool in ipairs(pools) do
            if #list >= MAX_MAP then return list end
            if not freshOnly or now - (pool.seen or 0) <= FRESH then
                local x, y
                if mapId == viewMap then
                    x, y = pool.x, pool.y
                else
                    local wx, wy, instance = World.YardsFromMap(mapId, pool.x, pool.y)
                    if wx then x, y = World.MapFromYards(instance, wx, wy, viewMap) end
                end
                if x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                    list[#list + 1] = { pool = pool, x = x, y = y }
                end
            end
        end
    end
    return list
end

local mapPins = {}
function Pins:RefreshMap()
    local map = WorldMapFrame
    local canvas = map and map.ScrollContainer and map.ScrollContainer.Child
    local list = {}
    if canvas and map:IsShown() and ns.Get("PoolPins") then list = Pins.OnMap(map:GetMapID()) end
    for i = 1, math.max(#list, #mapPins) do
        local entry, pin = list[i], mapPins[i]
        if entry and not pin then
            pin = NewPin(canvas, 16)
            pin:SetFrameLevel(canvas:GetFrameLevel() + 8)
            mapPins[i] = pin
        end
        if entry then
            -- Keep a steady on-screen size while the map zooms.
            local scale = canvas:GetScale()
            local size = 16 / ((scale and scale > 0) and scale or 1)
            pin:SetSize(size, size)
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", canvas, "TOPLEFT", entry.x * canvas:GetWidth(), -entry.y * canvas:GetHeight())
            pin.pool, pin.x, pin.y = entry.pool, entry.x, entry.y
            pin.icon:SetVertexColor(Pins.Tint(time() - (entry.pool.seen or 0)))
            pin:Show()
        elseif pin then
            pin:Hide()
        end
    end
end

-- Offset on the minimap, in pixels, for a pool dx yards east and dy yards north.
function Pins.RadarOffset(dx, dy, facing, viewRadius, pixelRadius, square)
    if facing then -- rotating minimap: turn the world so that "forward" is up
        local cos, sin = math.cos(facing), math.sin(facing)
        dx, dy = dx * cos + dy * sin, -dx * sin + dy * cos
    end
    local px, py = dx / viewRadius * pixelRadius, dy / viewRadius * pixelRadius
    local reach = square and math.max(math.abs(px), math.abs(py)) or math.sqrt(px * px + py * py)
    if reach > pixelRadius then
        px, py = px * pixelRadius / reach, py * pixelRadius / reach
    end
    return px, py
end

local radarPins = {}
function Pins:RefreshRadar()
    local list = {}
    local px, py, instance = World.PlayerYards()
    local mapId = World.MapId()
    if Minimap and px and mapId and ns.Get("PoolRadar") then
        for _, pool in ipairs(Pools:List(mapId)) do
            local wx, wy, poolInstance = World.YardsFromMap(mapId, pool.x, pool.y)
            if wx and poolInstance == instance then
                -- World x grows north, world y grows west.
                local east, north = py - wy, wx - px
                local distance = math.sqrt(east * east + north * north)
                if distance <= RANGE then
                    list[#list + 1] = { pool = pool, east = east, north = north, distance = distance,
                        x = pool.x, y = pool.y }
                end
            end
        end
        table.sort(list, function(a, b) return a.distance < b.distance end)
    end
    local radius = C_Minimap and C_Minimap.GetViewRadius and C_Minimap.GetViewRadius() or 150
    local rotate = GetCVarBool and GetCVarBool("rotateMinimap")
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    for i = 1, MAX_RADAR do
        local entry, pin = list[i], radarPins[i]
        if entry and not pin then
            pin = NewPin(Minimap, 12)
            pin:SetFrameLevel(Minimap:GetFrameLevel() + 4)
            radarPins[i] = pin
        end
        if entry then
            local x, y = Pins.RadarOffset(entry.east, entry.north, rotate and GetPlayerFacing() or nil,
                radius, Minimap:GetWidth() / 2 - 6, shape ~= "ROUND")
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", Minimap, "CENTER", x, y)
            pin.pool, pin.x, pin.y = entry.pool, entry.x, entry.y
            pin.icon:SetVertexColor(Pins.Tint(time() - (entry.pool.seen or 0)))
            pin:SetAlpha(math.max(0.5, 1 - 0.5 * entry.distance / RANGE))
            pin:Show()
        elseif pin then
            pin:Hide()
        end
    end
end

local driver = CreateFrame("Frame")
local elapsed = 0
driver:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + delta
    if elapsed < 0.2 or not ns.char or not ns.inWorld then return end
    elapsed = 0
    if Minimap and Minimap:IsShown() then ns.Safe(Pins.RefreshRadar, Pins) end
    if WorldMapFrame and WorldMapFrame:IsShown() then ns.Safe(Pins.RefreshMap, Pins) end
end)
