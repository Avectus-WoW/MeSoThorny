-------------------------------------------------------------------------------
--  MeSoThorny - options (the game's own Settings window: Options > AddOns)
-------------------------------------------------------------------------------
local _, ns = ...
if not ns.BUFF then return end

local category

function ns.OpenOptions()
    if InCombatLockdown() then
        ns.Print("The options can't open in combat.")
        return
    end
    if category and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
    end
end

local enabledSetting
function ns.SetEnabled(v)
    if enabledSetting then
        enabledSetting:SetValue(v and true or false) -- runs the change callback
    else
        ns.db.enabled = v and true or false
        ns.Refresh()
    end
    ns.Print(ns.db.enabled and "Reminders on." or "Reminders off.")
end

function ns.RegisterSettings()
    if not (Settings and Settings.RegisterVerticalLayoutCategory and Settings.RegisterAddOnSetting) then return end
    local db, defaults = ns.db, ns.DEFAULTS
    local spell = ns.SpellName()
    local layout
    category, layout = Settings.RegisterVerticalLayoutCategory("MeSoThorny")

    local function Register(key, name, onChange)
        local setting = Settings.RegisterAddOnSetting(category, "MeSoThorny_" .. key, key, db,
            type(defaults[key]), name, defaults[key])
        setting:SetValueChangedCallback(function(_, value) onChange(value) end)
        return setting
    end

    enabledSetting = Register("enabled", "Enabled", function() ns.Refresh() end)
    Settings.CreateCheckbox(category, enabledSetting,
        "Checked: show a button for each group member missing your " .. spell
        .. (ns.BUFF.pet and " (while your Imp is out)" or "")
        .. ". Click a button to cast it on them, even in combat.\n\n"
        .. "Unchecked: no buttons.")

    local maxMin = ns.BUFF.maxMinutes
    local options = Settings.CreateSliderOptions(0, maxMin, 1)
    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(v)
        v = math.floor(v + 0.5)
        if v == 0 then return "Only when missing" end
        return v .. (v == 1 and " min" or " mins")
    end)
    Settings.CreateSlider(category,
        Register("cutoff", "Remind When Under", function(v)
            db.cutoff = math.floor((tonumber(v) or 0) + 0.5)
            ns.Refresh()
        end),
        options,
        "A member also gets a button when their " .. spell .. " has less than this many minutes left, "
        .. "so you can refresh it before it drops. At 0 you're reminded only once it's gone.\n\n"
        .. "In combat the game can hide how long a buff has left. Then only a missing buff shows.")

    local tankModeTip = "Checked: when you're marked as tank and MeSoThorny leaves Thorns to a "
        .. "stronger druid (so you have no buttons), you still get an entry for yourself while "
        .. "your Thorns is missing or running low. Clicking it whispers that druid your Tank "
        .. "Whisper message (set it on the Tank Whisper page). It never casts.\n\n"
        .. "Unchecked: no entry for yourself; the stronger druid sees you in their list."

    local function ModeOptions()
        local c = Settings.CreateControlTextContainer()
        c:Add("list", "List")
        c:Add("icons", "Icons")
        return c:GetData()
    end
    if Settings.CreateDropdown and Settings.CreateControlTextContainer then
        Settings.CreateDropdown(category,
            Register("mode", "Display", function() ns.Refresh() end),
            ModeOptions,
            "List: a row per member with their name, your expected damage per hit and "
            .. "\"missing\" or the time left.\n\n"
            .. "Icons: a " .. spell .. " icon per member with their name under it. A red border "
            .. "means missing; a countdown on the icon means it's running low.")
    end

    local function GrowOptions()
        local c = Settings.CreateControlTextContainer()
        c:Add("down", "Down")
        c:Add("up", "Up")
        c:Add("right", "Right")
        c:Add("left", "Left")
        return c:GetData()
    end
    if Settings.CreateDropdown and Settings.CreateControlTextContainer then
        Settings.CreateDropdown(category,
            Register("grow", "Grow Direction", function() ns.SetGrow() end),
            GrowOptions,
            "Which way more buttons are added, in both List and Icons. The first button stays "
            .. "put. The Tank Mode entry sits on the other side of the first button.")
    end

    Settings.CreateCheckbox(category,
        Register("tanksOnly", "Show Tanks Only", function() ns.Refresh() end),
        "Checked: only group members marked as tank get a button: the Tank role "
        .. "(Role Check or Set Role) or the raid's Main Tank assignment. That includes you "
        .. "when you're the tank. Nobody marked as tank means no buttons, solo too.\n\n"
        .. "Unchecked: everyone in the group.")

    if ns.BUFF.key == "THORNS" then
        Settings.CreateCheckbox(category,
            Register("tankMode", "Tank Mode", function() ns.Refresh() end), tankModeTip)
    end

    Settings.CreateCheckbox(category,
        Register("defer", "Leave It to a Stronger Caster", function() ns.Refresh() end),
        "Checked: when another MeSoThorny user in your group casts a stronger " .. spell
        .. ", only they get the buttons. Yours come back if they die, leave, go offline"
        .. (ns.BUFF.pet and ", dismiss their Imp" or "") .. " or turn MeSoThorny off.\n\n"
        .. "Strength is the rank's damage plus " .. math.floor(ns.BUFF.coef * 100 + 0.5) .. "% of spell power"
        .. (ns.BUFF.coefAssumed and " (an assumption: Fire Shield's real scaling hasn't been measured)" or "")
        .. " ("
        .. (ns.BUFF.school == 4 and "Nature" or "Fire") .. "). Ties go to the first name "
        .. "alphabetically.\n\nUnchecked: you always get the buttons.")

    if ns.BUFF.key == "THORNS" then
        Settings.CreateCheckbox(category,
            Register("whisperStronger", "Whisper the Stronger Druid When I Tank", function() ns.Refresh() end),
            "Checked: while you're marked as tank and your own Thorns is missing or running low, "
            .. "and another MeSoThorny druid in the group casts a stronger one, MeSoThorny whispers "
            .. "them once to ask for it. Only druids are whispered. It asks again only after Thorns "
            .. "has been back up, and never more than once a minute.\n\n"
            .. "Change the message on the Tank Whisper page below, or with /thorny message <text>.\n\n"
            .. "Needs Leave It to a Stronger Caster on (that's how it knows who's stronger).\n\n"
            .. "Unchecked: no whispers.")
    end

    Settings.CreateCheckbox(category,
        Register("showMinimap", "Show the Minimap Button", function(v)
            if ns.SetMinimapShown then ns.SetMinimapShown(v) end
        end),
        "Checked: a MeSoThorny button on the minimap.\n\nUnchecked: no minimap button. "
        .. "Type /thorny to open these options.")

    if CreateSettingsButtonInitializer and layout then
        layout:AddInitializer(CreateSettingsButtonInitializer("Move in Edit Mode", "Edit Mode",
            function() ns.OpenEditMode() end,
            "Closes the options and opens the game's Edit Mode. Drag the blue MeSoThorny box "
            .. "(it shows sample buttons) to move them. Same as Game Menu > Edit Mode.", false))
        layout:AddInitializer(CreateSettingsButtonInitializer("Preview", "Show / Hide",
            function() ns.SetPreview(not ns.preview) end,
            "Shows sample buttons in your current look and grow direction, with a blue box you "
            .. "can drag to move them, without Edit Mode. Close the options to see it. Click "
            .. "again or type /thorny preview to turn it off; combat turns it off too.", false))
        layout:AddInitializer(CreateSettingsButtonInitializer("Button Position", "Reset",
            function() ns.ResetPosition() end,
            "Puts the buttons back near the middle of the screen. To move them, open Edit Mode "
            .. "(Game Menu > Edit Mode) and drag the blue MeSoThorny box.", false))
    end

    Settings.RegisterAddOnCategory(category)
    if ns.BUFF.key == "THORNS" then ns.RegisterWhisperPage(category) end
end

-- A sub-page with a text box for the tank whisper (the settings list has no
-- text control).
function ns.RegisterWhisperPage(parent)
    if not Settings.RegisterCanvasLayoutSubcategory then return end
    local db, defaults = ns.db, ns.DEFAULTS
    local page = CreateFrame("Frame")

    local title = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Tank Whisper")

    local help = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    help:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    help:SetWidth(560)
    help:SetJustifyH("LEFT")
    help:SetText("What MeSoThorny whispers to a stronger druid when you're tanking without Thorns "
        .. "(with Whisper the Stronger Druid When I Tank checked). Press Enter to save.")

    local box = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
    box:SetSize(440, 24)
    box:SetPoint("TOPLEFT", help, "BOTTOMLEFT", 6, -14)
    box:SetAutoFocus(false)
    box:SetMaxLetters(255)

    local saved = page:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    saved:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -6)

    local function Show()
        box:SetText(ns.WhisperMessage())
        box:SetCursorPosition(0)
        saved:SetText("")
    end
    local function Save()
        local text = strtrim(box:GetText() or "")
        db.whisperMsg = text ~= "" and text or defaults.whisperMsg
        Show()
        saved:SetText("Saved.")
    end
    box:SetScript("OnEnterPressed", function(self) Save(); self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) Show(); self:ClearFocus() end)

    local reset = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    reset:SetSize(120, 22)
    reset:SetPoint("LEFT", box, "RIGHT", 10, 0)
    reset:SetText("Reset")
    reset:SetScript("OnClick", function()
        db.whisperMsg = defaults.whisperMsg
        Show()
        saved:SetText("Back to the default.")
    end)
    reset:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Reset", 1, 1, 1)
        GameTooltip:AddLine("Back to \"" .. defaults.whisperMsg .. "\"", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    reset:SetScript("OnLeave", GameTooltip_Hide)

    page:SetScript("OnShow", Show)
    Settings.RegisterCanvasLayoutSubcategory(parent, page, "Tank Whisper")
end
