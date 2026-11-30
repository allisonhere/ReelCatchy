-- Namespace, event dispatch, internal messages, chat output, slash commands and lifecycle.
local addonName, ns = ...
local L = ns.L

ns.name = addonName
ns.title = "Reel Catchy"
ns.media = "Interface\\AddOns\\" .. addonName .. "\\media\\"
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version")) or "dev"

-- Run a callback so that one failing module never stops the others.
local function Report(message)
    local handler = geterrorhandler and geterrorhandler()
    if handler then handler(message) end
end

function ns.Safe(fn, ...)
    local ok, a, b, c = pcall(fn, ...)
    if not ok then Report(a) return nil end
    return a, b, c
end

---------------------------------------------------------------- game events
local frame = CreateFrame("Frame")
local handlers = {}

function ns.On(event, fn)
    local list = handlers[event]
    if not list then
        list = {}
        handlers[event] = list
        -- Some events do not exist on every client.
        pcall(frame.RegisterEvent, frame, event)
    end
    list[#list + 1] = fn
end

function ns.Dispatch(event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do ns.Safe(list[i], ...) end
end

frame:SetScript("OnEvent", function(_, event, ...) ns.Dispatch(event, ...) end)

---------------------------------------------------------------- internal messages
local listeners = {}

function ns.Listen(message, fn)
    listeners[message] = listeners[message] or {}
    table.insert(listeners[message], fn)
end

function ns.Emit(message, ...)
    for _, fn in ipairs(listeners[message] or {}) do ns.Safe(fn, ...) end
end

---------------------------------------------------------------- output
function ns.Print(text, ...)
    if select("#", ...) > 0 then text = string.format(text, ...) end
    local chat = DEFAULT_CHAT_FRAME
    if chat then chat:AddMessage("|cff6bdec2" .. ns.title .. ":|r " .. text) end
end

function ns.Alert(text, ...)
    if select("#", ...) > 0 then text = string.format(text, ...) end
    if UIErrorsFrame then
        UIErrorsFrame:AddMessage(text, 1, 0.45, 0.35)
    else
        ns.Print(text)
    end
end

---------------------------------------------------------------- slash commands
local commands, commandOrder = {}, {}

-- handler(argumentString) returns false when the arguments make no sense.
function ns.AddCommand(name, usage, help, handler)
    if not commands[name] then commandOrder[#commandOrder + 1] = name end
    commands[name] = { usage = usage, help = help, handler = handler }
end

local function Help()
    ns.Print(L["Commands (/catchy or /ca):"])
    for _, name in ipairs(commandOrder) do
        local command = commands[name]
        ns.Print("  |cffffd36a%s|r  %s", command.usage, command.help)
    end
end

function ns.RunCommand(line)
    local name, rest = string.match(line or "", "^%s*(%S*)%s*(.-)%s*$")
    name = string.lower(name or "")
    if name == "" then
        ns.Emit("window:toggle")
    elseif name == "help" then
        Help()
    else
        local command = commands[name]
        if not command then
            ns.Print(L["Unknown command '%s'."], name)
            Help()
        elseif command.handler(rest or "") == false then
            ns.Print(L["Usage: /ca %s"], command.usage)
        end
    end
end

SLASH_REELCATCHY1 = "/catchy"
SLASH_REELCATCHY2 = "/ca"
SlashCmdList.REELCATCHY = ns.RunCommand

---------------------------------------------------------------- lifecycle
-- "ready"  saved variables are loaded
-- "login"  the player exists; secure frames may be prepared
-- "world"  first frame after entering the world
-- "logout" restore anything the addon changed
ns.inWorld = false
local announcedWorld = false

ns.On("ADDON_LOADED", function(loaded)
    if loaded ~= addonName then return end
    ns.Emit("ready")
end)

ns.On("PLAYER_LOGIN", function()
    ns.Emit("login")
end)

ns.On("PLAYER_ENTERING_WORLD", function()
    ns.inWorld = true
    ns.Emit("entering")
    if announcedWorld then ns.Emit("inventory") return end
    announcedWorld = true
    C_Timer.After(0, function()
        ns.Emit("world")
        ns.Emit("inventory")
        if ns.Get("LoadMessage") then
            ns.Print(L["version %s ready. Type /ca to open."], ns.version)
        end
    end)
end)

ns.On("PLAYER_LEAVING_WORLD", function() ns.inWorld = false end)
ns.On("PLAYER_LOGOUT", function() ns.Emit("logout") end)

local function Inventory()
    if ns.inWorld then ns.Emit("inventory") end
end
ns.On("BAG_UPDATE_DELAYED", Inventory)
ns.On("PLAYER_EQUIPMENT_CHANGED", function()
    if ns.inWorld then
        ns.Emit("equipment")
        ns.Emit("inventory")
    end
end)
