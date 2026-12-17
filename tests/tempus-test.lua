-- Pages are hosted in Tempus when it is present, and its accent is followed.
local W = dofile("tests/wow.lua")
W.Item(6256, "Fishing Pole", 2, 20, "INVTYPE_2HWEAPON")
W.worn[16] = 6256
function hooksecurefunc(object, name, fn)
    local old = object[name]
    object[name] = function(...) old(...) fn(...) end
end

-- the parts of Tempus this addon touches
local accentFns, built, enabled = {}, {}, true
local HostPage = {}
HostPage.__index = HostPage
function HostPage:Add(widget) widget:SetParent(self.frame) self.widgets[#self.widgets + 1] = widget end
function HostPage:Newline() end
function HostPage:Section() end
function HostPage:Refresh() for _, w in ipairs(self.widgets) do w:Refresh() end end
Tempus = { accent = { 1, 0, 0 }, pageSections = { { key = "general" } }, pages = {}, Options = { pages = {} },
    Style = { OnAccent = function(fn) accentFns[#accentFns + 1] = fn fn() end } }
function Tempus:RegisterPlugin(key, def) self.plugin = key end
function Tempus:PluginEnabled() return enabled end
function Tempus:RegisterPage(section, def) def.section = section self.pages[#self.pages + 1] = def end
function Tempus.Options:Select(key)
    for _, def in ipairs(Tempus.pages) do
        if def.key == key then
            if not self.pages[key] then
                self.pages[key] = setmetatable({ frame = CreateFrame("Frame"), widgets = {} }, HostPage)
                def.build(self.pages[key])
                built[#built + 1] = key
            end
            self.current = key
            self.pages[key]:Refresh()
        end
    end
end
function Tempus.Options:Open(key)
    if not TempusOptionsFrame then CreateFrame("Frame", "TempusOptionsFrame") end
    TempusOptionsFrame:Show()
    self:Select(key)
end
function Tempus.Options:Refresh() self.pages[self.current]:Refresh() end

local ns = W.Start()
W.Check()
assert(ns.Kit.AC[1] == 1 and ns.Kit.AC[2] == 0, "accent followed")
Tempus.accent[1], Tempus.accent[2] = 0, 1
accentFns[1]()
assert(ns.Kit.AC[2] == 1, "accent followed live")
assert(Tempus.plugin == "catchy" and Tempus.pageSections[2].key == "professions" and Tempus.pageSections[2].label == "Professions")
assert(#Tempus.pages == #ns.Window:Pages() and Tempus.pages[1].key == "catchy_locations")
assert(Tempus.pages[1].section == "professions" and Tempus.pages[1].label:find("^Catchy: ") and Tempus.pages[1].order > 10, "pages sit in Professions, after Tempus's own")

for _, def in ipairs(ns.Window:Pages()) do
    ns.Window:Show(def.key)
    ns.Window:Refresh()
    W.Advance(0.1)
    W.Check()
    assert(ns.Window:IsShown() and ns.Window:Current() == def.key, def.key)
end
assert(#built == #ns.Window:Pages() and not ReelCatchyWindow, "hosted, not in our own window")
ns.Set("PetMode", "chosen") ns.Set("EasyCast", false)
W.Check()
ns.Window:Toggle(ns.Window:Current())
assert(not ns.Window:IsShown(), "toggling closes the host window")
Tempus.Options:Open("catchy_casting")
assert(ns.char.lastPage == "casting")
TempusOptionsFrame:Hide()

-- with the plugin off, the addon's own window opens
enabled = false
ns.Window:Show("general")
assert(ReelCatchyWindow:IsShown() and ns.Window:Current() == "general")
W.Check()
print("tempus test: ok")
