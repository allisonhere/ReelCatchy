-- The fishing macro and the "Go fishing" key binding that triggers it.
local _, ns = ...
local L, Api = ns.L, ns.Api

local Macro = {}
ns.Macro = Macro

local BINDING = "REELCATCHY_FISH"
local ICON = "INV_Fishingpole_02"
local owner = CreateFrame("Frame")
local dirty = false
local planned -- the action currently written into the macro

BINDING_HEADER_REELCATCHY = ns.title
BINDING_NAME_REELCATCHY_TOGGLE = L["Open or close the window"]
BINDING_NAME_REELCATCHY_LOCATIONS = L["Open fishing locations"]
BINDING_NAME_REELCATCHY_SETTINGS = L["Open settings"]
BINDING_NAME_REELCATCHY_SWITCH = L["Swap fishing gear"]
BINDING_NAME_REELCATCHY_FISH = L["Go fishing"]

function Macro.Body(action, preventRecast)
    if action.kind == "item" or action.kind == "toy" then
        local body = "#showtooltip\n/use item:" .. action.id
        if action.slot then body = body .. "\n/use " .. action.slot end
        return body
    elseif action.kind == "macro" then
        return action.text
    end
    local spell = action.name or ns.Channel.SpellName()
    if preventRecast then
        return "#showtooltip\n/cast [nochanneling] " .. spell
    end
    return "#showtooltip\n/stopcasting\n/cast " .. spell
end

local function Name()
    local name = ns.Get("MacroName")
    if not name or name:match("^%s*$") then name = "ReelCatchy" end
    return string.sub(name, 1, 16)
end

local written -- name and body last saved, to avoid needless edits
local function Write(body)
    if not (GetMacroIndexByName and CreateMacro) then return false end
    local name = Name()
    if (GetMacroIndexByName(name) or 0) > 0 then
        if written ~= name .. body then EditMacro(name, name, nil, body) end
        written = name .. body
        return true
    end
    local perCharacter = ns.Get("MacroPerCharacter")
    local account, character = GetNumMacros()
    local used = perCharacter and character or account
    local limit = perCharacter and (MAX_CHARACTER_MACROS or 18) or (MAX_ACCOUNT_MACROS or 120)
    if used >= limit then
        ns.Alert(L["No macro slots left; delete a macro and try again."])
        return false
    end
    CreateMacro(name, ICON, body, perCharacter)
    written = name .. body
    return true
end

-- Changing override bindings raises UPDATE_BINDINGS, so only touch them when needed.
local bound = ""
local function Bind(keys)
    local signature = table.concat(keys, ",") .. (keys[1] and Name() or "")
    if signature == bound then return end
    bound = signature
    ClearOverrideBindings(owner)
    for _, key in ipairs(keys) do SetOverrideBinding(owner, true, key, "MACRO " .. Name()) end
end

-- Write the macro with the next planned action and (re)bind the key.
function Macro:Update(create)
    if Api.InCombat() then
        dirty = true
        return false
    end
    dirty = false
    local keys = {}
    if GetBindingKey then keys = { GetBindingKey(BINDING) } end
    local exists = GetMacroIndexByName and (GetMacroIndexByName(Name()) or 0) > 0
    if not (create or keys[1] or (exists and ns.Get("MacroEnabled"))) then
        Bind({})
        return false
    end
    -- Click gates (such as the contest's) judge the pointer, so they do not apply here.
    local action = ns.Planner:Next()
    local body
    if action ~= "wait" then
        action = action or ns.EasyCast:CastAction()
        planned = action
        body = Macro.Body(action.kind == "action" and { kind = "spell" } or action, ns.Get("PreventRecast"))
    else
        planned = nil -- a lure is still landing: pressing the key must not cancel it
        body = "#showtooltip"
        C_Timer.After(8.5, function() Macro:Update() end)
    end
    if not Write(body) then return false end
    Bind(keys)
    return true
end

local queued = false
local function Soon()
    if queued then return end
    queued = true
    C_Timer.After(0.3, function()
        queued = false
        if ns.char then Macro:Update() end
    end)
end

ns.Listen("cast:stop", Soon)
ns.Listen("inventory", Soon)
ns.Listen("world", Soon)
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellId)
    if unit ~= "player" then return end
    -- The item in the macro was used if the spell that succeeded was not Fishing.
    if planned and not planned.cast and Api.Readable(spellId) and spellId ~= ns.Channel.SPELL
        and planned.id and Api.ItemSpell(planned.id) == spellId then
        ns.Planner:Consume(planned)
        planned = nil
    end
    Soon()
end)
ns.On("UPDATE_BINDINGS", function() if ns.inWorld then Soon() end end)
ns.On("PLAYER_REGEN_ENABLED", function() if dirty then Macro:Update() end end)

-- Runs when the key is pressed before the override binding exists.
function ReelCatchy_Fish()
    if Macro:Update(true) then ns.Print(L["Fishing macro ready; press the key again."]) end
end

ns.AddCommand("macro", "macro", L["create or update the fishing macro"], function()
    if Macro:Update(true) then
        ns.EasyCast.clickedAt, ns.EasyCast.firstLootPending = GetTime(), true
        ns.Print(L["Macro '%s' updated."], Name())
    end
end)

ns.Option({ key = "MacroEnabled", default = false, page = "macros", kind = "toggle", scope = "account",
    label = L["Keep the fishing macro up to date"] })
ns.Option({ key = "MacroPerCharacter", default = false, page = "macros", kind = "toggle", scope = "account",
    label = L["Make it a character macro"] })
ns.Option({ key = "PreventRecast", default = false, page = "macros", kind = "toggle", scope = "account",
    label = L["Do not recast while the line is out"],
    onChange = function()
        if GetMacroIndexByName and (GetMacroIndexByName(Name()) or 0) > 0 then Macro:Update(true) end
    end })
ns.Option({ key = "MacroName", default = "ReelCatchy", page = "macros", kind = "text", scope = "account",
    label = L["Macro name"] })
