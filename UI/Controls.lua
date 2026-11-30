-- Settings controls. Each builder returns a frame with :Refresh() and a height.
local _, ns = ...
local L = ns.L
local K = ns.Kit
local C, AC = K.C, K.AC

local Controls = {}
ns.Controls = Controls

local DIM = 0.45

local function Base(parent, def, width, height)
    local control = CreateFrame("Frame", nil, parent)
    control:SetSize(width, height)
    control.height = height
    control:EnableMouse(true)
    control:SetScript("OnEnter", function(self)
        K.Tooltip(self, def.label, def.tooltip, not self.enabled and self.reason or nil)
    end)
    control:SetScript("OnLeave", K.HideTooltip)
    function control:ApplyState()
        self.enabled, self.reason = ns.Options:State(def)
        self:SetAlpha(self.enabled and 1 or DIM)
    end
    return control
end

-- Children that capture the mouse must show the same tooltip as their row.
local function Forward(child, control)
    child:HookScript("OnEnter", function() local f = control:GetScript("OnEnter") if f then f(control) end end)
    child:HookScript("OnLeave", K.HideTooltip)
end

local function Label(control, def, width)
    local label = K.Text(control, 12)
    label:SetWidth(width)
    label:SetText(def.label)
    return label
end

function Controls.toggle(parent, def, width)
    local control = Base(parent, def, width, 28)
    local switch = CreateFrame("Button", nil, control)
    switch:SetSize(34, 18)
    switch:SetPoint("LEFT")
    local track = K.Tex(switch, "BACKGROUND", C.field)
    track:SetAllPoints()
    K.Border(switch)
    local knob = K.Tex(switch, "ARTWORK", C.muted)
    knob:SetSize(12, 12)
    Label(control, def, width - 44):SetPoint("LEFT", switch, "RIGHT", 10, 0)
    switch:SetScript("OnClick", function()
        if control.enabled then
            ns.Set(def.key, not ns.Get(def.key))
            ns.Window:Refresh()
        end
    end)
    Forward(switch, control)
    control.Click = switch
    function control:Refresh()
        self:ApplyState()
        local on = ns.Get(def.key)
        knob:ClearAllPoints()
        knob:SetPoint(on and "RIGHT" or "LEFT", on and -3 or 3, 0)
        if on then
            knob:SetVertexColor(0.96, 0.94, 0.86, 1)
            track:SetVertexColor(AC[1] * 0.6, AC[2] * 0.6, AC[3] * 0.6, 1)
        else
            knob:SetVertexColor(C.muted[1], C.muted[2], C.muted[3], 1)
            track:SetVertexColor(C.field[1], C.field[2], C.field[3], 1)
        end
    end
    return control
end

function Controls.slider(parent, def, width)
    local control = Base(parent, def, width, 48)
    Label(control, def, width - 80):SetPoint("TOPLEFT", 0, -4)
    local readout = K.Text(control, 11, C.gold)
    readout:SetPoint("BOTTOMRIGHT", 0, 6)
    readout:SetJustifyH("RIGHT")
    local value = K.StyledEditBox(control, 52, 20)
    value:SetPoint("TOPRIGHT", 0, 0)
    local slider = CreateFrame("Slider", nil, control)
    slider:SetOrientation("HORIZONTAL")
    slider:SetSize(width - 70, 16)
    slider:SetPoint("BOTTOMLEFT", 0, 4)
    slider:SetMinMaxValues(def.min, def.max)
    slider:SetValueStep(def.step or 1)
    slider:SetObeyStepOnDrag(true)
    local rail = K.Tex(slider, "BACKGROUND", C.field)
    rail:SetPoint("LEFT")
    rail:SetPoint("RIGHT")
    rail:SetHeight(4)
    local thumb = K.Tex(slider, "ARTWORK", AC)
    thumb:SetSize(10, 16)
    slider:SetThumbTexture(thumb)
    local updating = false
    local function Apply(v)
        local step = def.step or 1
        v = math.floor((v - def.min) / step + 0.5) * step + def.min
        ns.Set(def.key, v)
        control:Refresh()
    end
    slider:SetScript("OnValueChanged", function(_, v)
        if not updating and control.enabled then Apply(v) end
    end)
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", function(_, delta)
        if control.enabled then Apply(ns.Get(def.key) + delta * (def.step or 1)) end
    end)
    value:SetScript("OnEnterPressed", function(self)
        local v = tonumber(self:GetText())
        if v and control.enabled then ns.Set(def.key, v) end
        self:ClearFocus()
        control:Refresh()
    end)
    Forward(slider, control)
    function control:Refresh()
        self:ApplyState()
        local v = ns.Get(def.key)
        updating = true
        slider:SetValue(v)
        updating = false
        slider:EnableMouse(self.enabled)
        value:SetText(tostring(v))
        readout:SetText(def.format and def.format(v) or "")
    end
    return control
end

local function Choices(def)
    local source = type(def.choices) == "function" and def.choices() or def.choices
    local items = {}
    for _, pair in ipairs(source or {}) do items[#items + 1] = { value = pair[1], label = pair[2] } end
    return items
end

local function Dropdown(parent, def, width, onClick)
    local control = Base(parent, def, width, 48)
    Label(control, def, width):SetPoint("TOPLEFT", 0, -2)
    local button = K.FlatButton(control, "", width, 24, function(self)
        if control.enabled then onClick(control, self) end
    end)
    button:SetPoint("BOTTOMLEFT", 0, 4)
    Forward(button, control)
    control.button = button
    return control
end

function Controls.choice(parent, def, width)
    local control = Dropdown(parent, def, width, function(_, button)
        K.OpenMenu(button, Choices(def), ns.Get(def.key), function(value)
            ns.Set(def.key, value)
            ns.Window:Refresh()
        end)
    end)
    function control:Refresh()
        self:ApplyState()
        local current, text = ns.Get(def.key), nil
        for _, item in ipairs(Choices(def)) do if item.value == current then text = item.label end end
        self.button.text:SetText(text or tostring(current))
    end
    return control
end

function Controls.multi(parent, def, width)
    local control = Dropdown(parent, def, width, function(self, button)
        K.OpenMultiMenu(button, Choices(def), function(value) return ns.Get(def.key)[value] == true end,
            function(value)
                local chosen = ns.Get(def.key)
                chosen[value] = not chosen[value] or nil
                ns.Set(def.key, chosen)
                self:Refresh()
            end)
    end)
    function control:Refresh()
        self:ApplyState()
        local n = 0
        for _ in pairs(ns.Get(def.key)) do n = n + 1 end
        self.button.text:SetText(string.format(L["%d chosen"], n))
    end
    return control
end

function Controls.text(parent, def, width)
    local control = Base(parent, def, width, 48)
    Label(control, def, width):SetPoint("TOPLEFT", 0, -2)
    local box = K.StyledEditBox(control, width, 24)
    box:SetPoint("BOTTOMLEFT", 0, 4)
    box:SetMaxLetters(32)
    local function Commit(self)
        if control.enabled then ns.Set(def.key, self:GetText()) end
    end
    box:SetScript("OnEnterPressed", function(self) Commit(self) self:ClearFocus() end)
    box:HookScript("OnEditFocusLost", Commit)
    Forward(box, control)
    function control:Refresh()
        self:ApplyState()
        box:SetText(ns.Get(def.key) or "")
    end
    return control
end
