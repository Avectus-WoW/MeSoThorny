-------------------------------------------------------------------------------
--  MeSoThorny - Edit Mode
--
--  While the game's Edit Mode is open, or in Preview (/thorny preview), a
--  highlighted box covers sample buttons in the current look. Dragging it
--  moves the buttons. The position is saved
--  per character in MeSoThornyDB, not in the Edit Mode layout, so it is the
--  same in every layout.
--
--  Edit Mode has no API for addon frames, so this watches its window opening
--  and closing (EditModeManagerFrame OnShow/OnHide).
-------------------------------------------------------------------------------
local _, ns = ...
if not ns.BUFF then return end

local overlay

local function Build()
    local anchor = ns.anchor
    overlay = CreateFrame("Frame", nil, anchor)
    overlay:SetFrameStrata("DIALOG")
    overlay:EnableMouse(true)
    overlay:RegisterForDrag("LeftButton")
    overlay:Hide()

    local fill = overlay:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.25, 0.55, 1, 0.15)

    -- A thin border, like Edit Mode's own selection boxes.
    local function Edge(p1, p2, horizontal)
        local t = overlay:CreateTexture(nil, "BORDER")
        t:SetColorTexture(0.35, 0.7, 1, 0.9)
        t:SetPoint(p1); t:SetPoint(p2)
        if horizontal then t:SetHeight(2) else t:SetWidth(2) end
    end
    Edge("TOPLEFT", "TOPRIGHT", true)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
    Edge("TOPLEFT", "BOTTOMLEFT", false)
    Edge("TOPRIGHT", "BOTTOMRIGHT", false)

    local label = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("BOTTOM", overlay, "TOP", 0, 3)
    label:SetText("MeSoThorny")
    overlay.label = label

    overlay:SetScript("OnDragStart", function()
        if InCombatLockdown() then return end
        anchor:StartMoving()
    end)
    overlay:SetScript("OnDragStop", function()
        anchor:StopMovingOrSizing()
        ns.SavePosition()
        ns.ApplyPosition() -- re-pin by the grow corner
    end)
    overlay:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("MeSoThorny", 0.4, 0.8, 0.4)
        GameTooltip:AddLine("Drag to move the " .. ns.SpellName() .. " buttons.", 1, 1, 1)
        GameTooltip:AddLine("/thorny reset puts them back in the middle.", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    overlay:SetScript("OnLeave", GameTooltip_Hide)
end

function ns.UpdateMover()
    if not overlay then return end
    -- Cover the samples: the anchor, plus the Tank Mode entry outside it.
    local l, t, r, b = ns.MoverInsets()
    local anchor = ns.anchor
    overlay:ClearAllPoints()
    overlay:SetPoint("TOPLEFT", anchor, "TOPLEFT", -l, t)
    overlay:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", r, -b)
    overlay:SetShown(ns.editing or ns.preview)
    overlay.label:SetText(ns.editing and "MeSoThorny"
        or "MeSoThorny preview: drag to move, /thorny preview to close")
end

local function SetEditing(on)
    if InCombatLockdown() then return end
    ns.editing = on
    ns.UpdateMover()
    ns.Refresh() -- shows or hides the samples
end

function ns.SetPreview(on)
    if on and InCombatLockdown() then
        ns.Print("The preview can't open in combat.")
        return
    end
    ns.preview = on and true or false
    ns.UpdateMover()
    ns.Refresh()
    if ns.preview then
        ns.Print("Preview on. Drag the blue box to move the buttons; /thorny preview turns it off.")
    else
        ns.Print("Preview off.")
    end
end

-- Closes the options and opens the game's Edit Mode, like Game Menu > Edit Mode.
function ns.OpenEditMode()
    if InCombatLockdown() then
        ns.Print("Edit Mode can't open in combat.")
        return
    end
    if not EditModeManagerFrame then
        ns.Print("This client has no Edit Mode. Use /thorny preview to move the buttons.")
        return
    end
    if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
    if not pcall(ShowUIPanel, EditModeManagerFrame) then
        ns.Print("Couldn't open Edit Mode. Open it from the Game Menu, or use /thorny preview.")
    end
end

function ns.InitEditMode()
    if not (EditModeManagerFrame and ns.anchor) then return end
    Build()
    EditModeManagerFrame:HookScript("OnShow", function() SetEditing(true) end)
    EditModeManagerFrame:HookScript("OnHide", function() SetEditing(false) end)
end
