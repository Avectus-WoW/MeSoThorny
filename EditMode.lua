-------------------------------------------------------------------------------
--  MeSoThorny - Edit Mode
--
--  While the game's Edit Mode is open, a highlighted box covers the buttons
--  (at least three rows tall, so there is something to grab with nobody
--  missing the buff). Dragging it moves the buttons. The position is saved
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
    overlay:SetAllPoints(anchor)
    overlay:SetFrameStrata("DIALOG")
    overlay:EnableMouse(true)
    overlay:RegisterForDrag("LeftButton")
    overlay:Hide()

    local fill = overlay:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.25, 0.55, 1, 0.3)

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
    label:SetPoint("CENTER")
    label:SetText("MeSoThorny")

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

local function SetEditing(on)
    if InCombatLockdown() then return end
    ns.editing = on
    if on then overlay:Show() else overlay:Hide() end
    ns.Refresh() -- resizes the box: at least three rows while editing
end

function ns.InitEditMode()
    if not (EditModeManagerFrame and ns.anchor) then return end
    Build()
    EditModeManagerFrame:HookScript("OnShow", function() SetEditing(true) end)
    EditModeManagerFrame:HookScript("OnHide", function() SetEditing(false) end)
end
