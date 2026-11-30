-- The outfit editor page: equipment slots around a 3D preview.
local _, ns = ...
local L = ns.L
local K = ns.Kit
local C = K.C

local WIDTH = K.COL_W * 2 + K.COL_GAP
local ICON, GAP, PAD = 36, 8, 12
local PANEL_H = PAD * 2 + 9 * (ICON + GAP)
local HEIGHT = PANEL_H + 78

local LEFT = { 1, 2, 3, 15, 5, 4, 19, 9 }
local RIGHT = { 10, 6, 7, 8, 11, 12, 13, 14 }
local WEAPONS = { 16, 17 }
local NAMES = { [1] = "HEAD", [2] = "NECK", [3] = "SHLD", [4] = "SHRT", [5] = "CHST", [6] = "WAST",
    [7] = "LEGS", [8] = "FEET", [9] = "WRST", [10] = "HAND", [11] = "RING", [12] = "RING", [13] = "TRNK",
    [14] = "TRNK", [15] = "BACK", [16] = "MAIN", [17] = "OFF", [19] = "TABD" }

local function Build(page)
    local Outfit = ns.Outfit
    local box = CreateFrame("Frame", nil, page.canvas)
    box:SetSize(WIDTH, HEIGHT)
    local panel = CreateFrame("Frame", nil, box)
    panel:SetSize(WIDTH, PANEL_H)
    panel:SetPoint("TOPLEFT")
    K.Tex(panel, "BACKGROUND", C.card):SetAllPoints()
    K.Border(panel)

    local model = CreateFrame("DressUpModel", nil, panel)
    model:SetSize(WIDTH - 2 * (PAD + ICON + 40), PANEL_H - 2 * PAD - ICON - GAP)
    model:SetPoint("TOP", 0, -PAD)

    local buttons = {}
    local function MakeSlot(slot, x, y, checkSide)
        local b = CreateFrame("Button", nil, panel)
        b:SetSize(ICON, ICON)
        b:SetPoint("TOPLEFT", x, y)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        K.Tex(b, "BACKGROUND", C.field):SetAllPoints()
        K.Border(b)
        b.label = K.Text(b, 9, C.muted)
        b.label:SetPoint("CENTER")
        b.label:SetText(L[NAMES[slot]])
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        -- Dropping an item places it; clicking with an empty cursor removes it.
        local function Receive()
            if not (CursorHasItem and CursorHasItem()) then return false end
            local kind, _, link = GetCursorInfo()
            if kind == "item" and link then
                local ok, reason = Outfit:Set(slot, link)
                if ok then ClearCursor() else ns.Alert(reason) end
            end
            return true
        end
        b:SetScript("OnReceiveDrag", Receive)
        b:SetScript("OnClick", function()
            if not Receive() then Outfit:Clear(slot) end
        end)
        b:SetScript("OnEnter", function(self)
            local entry = Outfit:Get(slot)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if entry then
                GameTooltip:SetHyperlink(entry.link)
                GameTooltip:AddLine(string.format(L["Style points: %d"], Outfit.ItemPoints(entry.link)), 1, 0.82, 0.36)
                GameTooltip:AddLine(L["Click to remove"], 0.68, 0.77, 0.74)
            else
                GameTooltip:SetText(L[NAMES[slot]], 1, 1, 1)
                GameTooltip:AddLine(L["Drag an item here"], 0.68, 0.77, 0.74)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", K.HideTooltip)

        local check = K.FlatButton(panel, "", 18, 18, function()
            local entry = Outfit:Get(slot)
            if entry then Outfit:SetUse(slot, not entry.use) end
        end)
        if checkSide == "RIGHT" then check:SetPoint("LEFT", b, "RIGHT", 6, 0)
        else check:SetPoint("RIGHT", b, "LEFT", -6, 0) end
        check:HookScript("OnEnter", function(self) K.Tooltip(self, L["Use this slot"]) end)
        check:HookScript("OnLeave", K.HideTooltip)
        b.check = check
        buttons[slot] = b
    end
    for i, slot in ipairs(LEFT) do MakeSlot(slot, PAD, -PAD - (i - 1) * (ICON + GAP), "RIGHT") end
    for i, slot in ipairs(RIGHT) do MakeSlot(slot, WIDTH - PAD - ICON, -PAD - (i - 1) * (ICON + GAP), "LEFT") end
    local bottom = -PANEL_H + PAD + ICON
    MakeSlot(WEAPONS[1], WIDTH / 2 - ICON - 20, bottom, "LEFT")
    MakeSlot(WEAPONS[2], WIDTH / 2 + 20, bottom, "RIGHT")

    local totals = K.Text(box, 13, C.gold)
    totals:SetPoint("TOPLEFT", 0, -PANEL_H - 10)
    local swap = K.FlatButton(box, L["Swap outfit"], 140, 28, function()
        local ok, reason = ns.Outfit:Switch()
        if ok == nil and reason then ns.Alert(reason) end
        box:Refresh()
    end)
    swap:SetPoint("TOPLEFT", 0, -PANEL_H - 34)
    local suggest = K.FlatButton(box, L["Suggest outfit"], 130, 28, function()
        if not Outfit:Suggest() then ns.Alert(L["No fishing gear found."]) end
    end)
    suggest:SetPoint("LEFT", swap, "RIGHT", 8, 0)
    local choose = K.FlatButton(box, "", 190, 28, function()
        ns.Switcher:Choose("outfit")
        box:Refresh()
    end)
    choose:SetPoint("LEFT", suggest, "RIGHT", 8, 0)
    local why = K.Text(box, 11, C.muted)
    why:SetPoint("TOPLEFT", 0, -PANEL_H - 66)
    why:SetWidth(WIDTH)

    local function Preview()
        model:SetUnit("player")
        for _, entry in pairs(Outfit.Store().slots) do
            if entry.use then pcall(model.TryOn, model, entry.link) end
        end
    end

    local shownLook
    function box:Refresh()
        local look = {}
        for slot, b in pairs(buttons) do
            local entry = Outfit:Get(slot)
            b.icon:SetShown(entry ~= nil)
            b.label:SetShown(entry == nil)
            b.check:SetShown(entry ~= nil)
            if entry then
                b.icon:SetTexture(ns.Api.ItemIcon(entry.link))
                b.icon:SetDesaturated(not entry.use)
                b.check.text:SetText(entry.use and "x" or "")
                if entry.use then look[#look + 1] = slot .. entry.link end
            end
        end
        table.sort(look)
        look = table.concat(look)
        if look ~= shownLook then -- resetting the model every refresh would make it flicker
            shownLook = look
            Preview()
        end
        local skill, style = Outfit:Points()
        totals:SetText(string.format(L["Fishing +%d, style %d"], skill, style))
        local ok, reason = Outfit:Check()
        swap:SetEnabled(ok)
        swap:SetAlpha(ok and 1 or 0.45)
        why:SetText(ok and "" or reason)
        local chosen = ns.Switcher:Current().key == "outfit"
        choose.text:SetText(chosen and L["Used for gear swapping"] or L["Use for gear swapping"])
        choose:SetActive(chosen)
        choose:SetShown(ns.Get("UseOutfit"))
    end
    -- Opening the page for the first time offers the best gear carried.
    box:SetScript("OnShow", function()
        if Outfit:IsEmpty() then Outfit:Suggest() end
        shownLook = nil
        box:Refresh()
    end)
    if Outfit:IsEmpty() then Outfit:Suggest() end

    local function Changed() if box:IsVisible() then box:Refresh() end end
    ns.Listen("outfit", Changed)
    ns.Listen("inventory", Changed)
    return box
end

ns.Window:SetPage({ key = "outfit_editor", section = "fishing", label = L["Outfit Editor"], order = 2.5,
    heavy = true,
    build = function(page)
        page:Section(L["Outfit Editor"], L["One fishing outfit. Drag items onto the slots and tick the ones to use."])
        page:Add(Build(page), HEIGHT, true)
        page:Options("outfit")
    end })
