-------------------------------------------------------------------------------
--  MeSoThorny
--
--  Watches your party or raid for your buff (a druid's Thorns, a warlock
--  Imp's Fire Shield) and lists everyone missing it, or with less than the
--  chosen minutes left, as clickable buttons that cast it on them.
--
--  The buttons are secure (SecureActionButtonTemplate), so they work in
--  combat. Combat locks secure frames: nothing can be shown, hidden, moved or
--  retargeted until it ends. So:
--    * Out of combat the list is rebuilt freely: only the members who need
--      the buff get a button, top to bottom.
--    * When combat starts (PLAYER_REGEN_DISABLED, the last moment changes are
--      allowed) every other member gets a button too, after the ones showing.
--      In combat only alpha changes: a button shows while its member needs
--      the buff and is invisible otherwise.
--    * When combat ends the list is rebuilt again.
--
--  In combat the game can hide aura data (secret values). A member whose aura
--  can't be read keeps whatever their button showed before; an expiry that
--  can't be read counts as "still up".
-------------------------------------------------------------------------------
local ADDON, ns = ...

local _, CLASS = UnitClass("player")

-- ranks: every rank of the buff, lowest first (any of them counts as up).
-- pet: cast by the pet (Fire Shield is the Imp's spell).
-- maxMinutes: the reminder slider's top end (just under the buff's duration).
local BUFFS = {
    DRUID = {
        ranks = { 467, 782, 1075, 8914, 9756, 9910 },
        base = { 3, 6, 9, 12, 15, 18 },     -- damage per hit, per rank
        school = 4,                          -- Nature (GetSpellBonusDamage)
        coef = 0.06,                         -- per hit, community-measured (since the Oct 8 build)
        key = "THORNS",
        fallbackName = "Thorns",
        maxMinutes = 9,
    },
    WARLOCK = {
        ranks = { 2947, 8316, 8317, 11770, 11771 },
        base = { 3, 6, 9, 11, 13 },
        school = 3,                          -- Fire
        coef = 0.06,                         -- ASSUMPTION: not measured, taken to match Thorns
        coefAssumed = true,                  -- shown as "assumed" in the options
        key = "FIRESHIELD",
        fallbackName = "Fire Shield",
        pet = true,
        maxMinutes = 29,
    },
}

local BUFF = BUFFS[CLASS]
ns.BUFF = BUFF
if not BUFF then return end -- other classes: the addon does nothing

local DEFAULTS = {
    enabled = true,
    cutoff = 1,          -- minutes; 0 = only when the buff is missing
    defer = true,        -- leave it to a stronger caster in the group (Comm.lua)
    tanksOnly = true,    -- list only members whose party/raid role is tank
    tankMode = true,     -- as a tank left to a stronger druid: list yourself; click = whisper them
    mode = "list",       -- "list": name rows; "icons": a row of spell icons
    grow = "down",       -- which way the buttons stack: "down", "up", "right", "left"
    whisperStronger = true, -- as a druid tank, whisper the stronger druid for Thorns
    whisperMsg = "May I please have Thorns, thank you.",
    showMinimap = true,
}

local BUTTON_W, BUTTON_H, GAP = 190, 22, 2       -- list mode rows
local ICON_SIZE, CELL_W, CELL_H, ICON_GAP = 36, 60, 50, 4 -- icon mode cells
local OUT_OF_RANGE_ALPHA = 0.45
local MAX_BUTTONS = 40

local db
local anchor            -- holds the buttons; Edit Mode moves it
local buttons = {}      -- [i] = secure button, created on demand
local shown = 0         -- buttons 1..shown are laid out
local roster = {}       -- scratch: current group unit tokens
local needList = {}     -- scratch: tokens that need the buff
local lastSig           -- what the last out-of-combat layout showed
local rosterDirty = false

local function Secret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff66cc66MeSoThorny:|r " .. msg)
end
ns.Print = Print

-------------------------------------------------------------------------------
--  The spell
-------------------------------------------------------------------------------
local spellName
function ns.SpellName()
    if not spellName then
        local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(BUFF.ranks[1])
        if type(n) == "string" and not Secret(n) then spellName = n end
    end
    return spellName or BUFF.fallbackName
end

function ns.SpellIcon()
    local t = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(BUFF.ranks[1])
    if t and not Secret(t) then return t end
    return "Interface\\Icons\\Spell_Nature_Thorns"
end

local function KnownPlayer(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, r = pcall(C_SpellBook.IsSpellKnown, id)
        if ok and r and not Secret(r) then return true end
    end
    if IsSpellKnown then
        local ok, r = pcall(IsSpellKnown, id)
        if ok and r and not Secret(r) then return true end
    end
    return false
end

-- Fire Shield: on the pet's action bar while the Imp is out.
-- Returns the rank index the Imp has (1 when the rank can't be told), or nil.
local function PetRank()
    if not UnitExists("pet") then return nil end
    local want = ns.SpellName()
    local found
    for i = 1, (NUM_PET_ACTION_SLOTS or 10) do
        local name, _, _, _, _, _, spellID = GetPetActionInfo(i)
        if spellID and not Secret(spellID) then
            for r, id in ipairs(BUFF.ranks) do
                if id == spellID then return r end
            end
        end
        if name and not Secret(name) and name == want then found = true end
    end
    for r = #BUFF.ranks, 1, -1 do
        if IsSpellKnown then
            local ok, known = pcall(IsSpellKnown, BUFF.ranks[r], true)
            if ok and known and not Secret(known) then return r end
        end
    end
    return found and 1 or nil
end

-- Whether you can cast the buff right now (learned; for Fire Shield, the
-- Imp is out). Cached; SPELLS_CHANGED / pet events refresh it.
local canCast = false
local myRank            -- index into BUFF.ranks of the best rank you cast
local function UpdateCanCast()
    myRank = nil
    if BUFF.pet then
        myRank = PetRank()
    else
        for i = #BUFF.ranks, 1, -1 do
            if KnownPlayer(BUFF.ranks[i]) then myRank = i; break end
        end
    end
    canCast = myRank ~= nil
    if ns.OnCasterChanged then ns.OnCasterChanged() end
end

function ns.CanCast() return canCast end
function ns.MyRank() return myRank end

-------------------------------------------------------------------------------
--  Group members and their buff
-------------------------------------------------------------------------------
local function BuildRoster()
    wipe(roster)
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do roster[#roster + 1] = "raid" .. i end
    else
        roster[1] = "player"
        for i = 1, GetNumSubgroupMembers() do roster[#roster + 1] = "party" .. i end
    end
    return roster
end

-- Marked as tank: the group role (Role Check / Set Role) or the raid's Main
-- Tank assignment. Secret reads count as "no".
local function IsTank(u)
    if UnitGroupRolesAssigned then
        local role = UnitGroupRolesAssigned(u)
        if not Secret(role) and role == "TANK" then return true end
    end
    if GetPartyAssignment then
        local ok, mt = pcall(GetPartyAssignment, "MAINTANK", u)
        if ok and not Secret(mt) and mt then return true end
    end
    return false
end
ns.IsTank = IsTank

-- Could they take the buff at all: a connected, living player (and a tank,
-- with Show Tanks Only). A check that reads secret counts as "yes".
local function Eligible(u)
    if not UnitExists(u) then return false end
    if db and db.tanksOnly and not IsTank(u) then return false end
    local isPlayer = UnitIsPlayer(u)
    if not Secret(isPlayer) and not isPlayer then return false end
    local online = UnitIsConnected(u)
    if not Secret(online) and not online then return false end
    local dead = UnitIsDeadOrGhost(u)
    if not Secret(dead) and dead then return false end
    return true
end

-- The damage per hit of the buff on them now, when the game shares it.
local function AuraDamage(aura)
    local pts = aura.points
    if type(pts) ~= "table" or Secret(pts) then return nil end
    local v = pts[1]
    if type(v) == "number" and not Secret(v) and v > 0 then return v end
    return nil
end

-- "missing", "low" (under the cutoff), "ok", or nil when it can't be read.
-- Also returns the seconds left and the current damage per hit when known.
local function Status(u)
    local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, u, ns.SpellName(), "HELPFUL")
    if not ok or Secret(aura) then return nil end
    if not aura then return "missing" end
    local dmg = AuraDamage(aura)
    local exp = aura.expirationTime
    if type(exp) ~= "number" or Secret(exp) or exp <= 0 then return "ok", nil, dmg end
    local left = exp - GetTime()
    local cutoff = (db and db.cutoff or 0) * 60
    if cutoff > 0 and left < cutoff then return "low", left, dmg end
    return "ok", left, dmg
end
ns.Status = Status

-- Damage per hit your cast would give: the rank's base damage plus the
-- coefficient times your spell power (Thorns 6% measured, Fire Shield 6%
-- assumed). nil while you can't cast it.
function ns.ExpectedDamage()
    local rank = ns.MyRank and ns.MyRank()
    local base = rank and BUFF.base[rank]
    if not base then return nil end
    local sp = ns.MySP and ns.MySP() or 0
    return math.floor(base + BUFF.coef * sp + 0.5), base, sp
end

local function Mode()
    return db and db.mode == "icons" and "icons" or "list"
end

local GROW_POINT = { down = "TOPLEFT", up = "BOTTOMLEFT", right = "TOPLEFT", left = "TOPRIGHT" }
local function Grow()
    local g = db and db.grow
    return GROW_POINT[g] and g or "down"
end

-- One cell's size and gap in the current look.
local function Cell()
    if Mode() == "icons" then return CELL_W, CELL_H, ICON_GAP end
    return BUTTON_W, BUTTON_H, GAP
end

-- Where cell i's top-left corner sits: the anchor point it hangs from and
-- the offset. Cell 1 is at the anchor's pinned edge (GROW_POINT).
local function CellOffset(i)
    local w, h, gap = Cell()
    local g = Grow()
    if g == "up" then return "BOTTOMLEFT", 0, (i - 1) * (h + gap) + h end
    if g == "right" then return "TOPLEFT", (i - 1) * (w + gap), 0 end
    if g == "left" then return "TOPRIGHT", -(i - 1) * (w + gap) - w, 0 end
    return "TOPLEFT", 0, -(i - 1) * (h + gap)
end

-- Puts a button in cell i (an icon is centered in its cell; its name hangs
-- below it).
local function PlaceInCell(b, i)
    local point, x, y = CellOffset(i)
    if Mode() == "icons" then x = x + (CELL_W - ICON_SIZE) / 2 end
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", anchor, point, x, y)
end

-- Ready: on and able to cast. Active: ready and not leaving it to a
-- stronger caster in the group (Comm.lua).
local function Ready()
    return db and db.enabled and canCast
end
ns.Ready = function() return Ready() and true or false end

local function Active()
    return Ready() and not (ns.DeferTo and ns.DeferTo())
end

-------------------------------------------------------------------------------
--  Buttons
-------------------------------------------------------------------------------
local function ButtonOnEnter(self)
    if self:GetAlpha() == 0 then return end -- a hidden combat slot
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("MeSoThorny", 0.4, 0.8, 0.4)
    local name = not InCombatLockdown() and self.unit and UnitName(self.unit)
    if type(name) == "string" and not Secret(name) then
        GameTooltip:AddLine("Click: cast " .. ns.SpellName() .. " on " .. name, 1, 1, 1)
    else
        GameTooltip:AddLine("Click: cast " .. ns.SpellName() .. " on this member", 1, 1, 1)
    end
    local dmg, base, sp = ns.ExpectedDamage()
    if dmg then
        GameTooltip:AddLine(("Yours: about %d damage per hit (%d + %d%% of %d spell power%s)"):format(
            dmg, base, math.floor(BUFF.coef * 100 + 0.5), sp,
            BUFF.coefAssumed and "; the 6% is an assumption" or ""), 0.8, 0.8, 0.8, true)
    end
    if self.curDamage then
        GameTooltip:AddLine(("On them now: %d damage per hit"):format(self.curDamage), 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
end

-- Both looks on a button: the list row and the icon. ApplyMode picks one.
local function Decorate(b)
    -- List look: a row with icon, name, expected damage and time.
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.65)

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetSize(BUTTON_H - 2, BUTTON_H - 2)
    icon:SetPoint("LEFT", 1, 0)
    icon:SetTexture(ns.SpellIcon())
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    b.nameText = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.nameText:SetPoint("LEFT", icon, "RIGHT", 5, 0)
    b.nameText:SetPoint("RIGHT", -92, 0)
    b.nameText:SetJustifyH("LEFT")
    b.nameText:SetWordWrap(false)

    b.timeText = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.timeText:SetPoint("RIGHT", -5, 0)
    b.timeText:SetJustifyH("RIGHT")

    b.dmgText = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.dmgText:SetPoint("RIGHT", -48, 0)
    b.dmgText:SetJustifyH("RIGHT")

    b.listParts = { bg, icon, b.nameText, b.timeText, b.dmgText }

    -- Icon look: the spell icon, a red border while missing, the time left
    -- on it while low, the name underneath.
    local big = b:CreateTexture(nil, "ARTWORK")
    big:SetSize(ICON_SIZE, ICON_SIZE)
    big:SetPoint("TOP", 0, 0)
    big:SetTexture(ns.SpellIcon())
    big:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    b.border = {}
    local function Edge(p1, p2, horizontal)
        local t = b:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(1, 0.1, 0.1, 1)
        t:SetPoint(p1, big, p1); t:SetPoint(p2, big, p2)
        if horizontal then t:SetHeight(2) else t:SetWidth(2) end
        b.border[#b.border + 1] = t
    end
    Edge("TOPLEFT", "TOPRIGHT", true)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
    Edge("TOPLEFT", "BOTTOMLEFT", false)
    Edge("TOPRIGHT", "BOTTOMRIGHT", false)

    b.countText = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.countText:SetPoint("CENTER", big, "CENTER", 0, 1)

    b.iconDmg = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    b.iconDmg:SetPoint("BOTTOMRIGHT", big, "BOTTOMRIGHT", -2, 2)

    b.iconName = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.iconName:SetPoint("TOP", big, "BOTTOM", 0, -2)
    b.iconName:SetWidth(CELL_W)
    b.iconName:SetWordWrap(false)

    b.iconParts = { big, b.countText, b.iconDmg, b.iconName }
end

local function Button(i)
    local b = buttons[i]
    if b then return b end
    b = CreateFrame("Button", "MeSoThornyButton" .. i, anchor, "SecureActionButtonTemplate")
    b:SetSize(BUTTON_W, BUTTON_H)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "spell")
    b:SetAttribute("spell", ns.SpellName())
    Decorate(b)

    b:SetScript("OnEnter", ButtonOnEnter)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:Hide()
    buttons[i] = b
    return b
end

-- Switches a button between the list and icon looks (out of combat).
local function ApplyMode(b, mode)
    if b.mode == mode then return end
    b.mode = mode
    local list = mode == "list"
    for _, r in ipairs(b.listParts) do r:SetShown(list) end
    for _, r in ipairs(b.iconParts) do r:SetShown(not list) end
    for _, t in ipairs(b.border) do t:Hide() end
    -- Icons: the button (and its click area) is just the icon; the name hangs
    -- below it, outside the button.
    if list then b:SetSize(BUTTON_W, BUTTON_H) else b:SetSize(ICON_SIZE, ICON_SIZE) end
end

local function SetNameText(b, u)
    local name = UnitName(u)
    b.nameText:SetText(name or "")
    b.iconName:SetText(name or "")
    local _, class = UnitClass(u)
    local c = class and not Secret(class) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    local r, g, bl = 1, 1, 1
    if c then r, g, bl = c.r, c.g, c.b end
    b.nameText:SetTextColor(r, g, bl)
    b.iconName:SetTextColor(r, g, bl)
end

local function InRange(u)
    local me = UnitIsUnit(u, "player")
    if me and not Secret(me) then return true end
    if C_Spell and C_Spell.IsSpellInRange and not BUFF.pet then
        local r = C_Spell.IsSpellInRange(ns.SpellName(), u)
        if r ~= nil and not Secret(r) then return r end
    end
    local inRange, checked = UnitInRange(u)
    if Secret(inRange) or Secret(checked) or not checked then return true end
    return inRange
end

-- One button's look for its member's current status.
local function Paint(b)
    local u = b.unit
    local st, left, cur
    if Active() and Eligible(u) then
        st, left, cur = Status(u)
        if st == nil then st = b.status end -- unreadable: keep what it showed
    end
    b.status, b.curDamage = st, cur
    local need = st == "missing" or st == "low"
    if not need then
        b:SetAlpha(0)
        return false
    end
    b:SetAlpha(InRange(u) and 1 or OUT_OF_RANGE_ALPHA)
    local low = st == "low" and left
    local clock = low and ("%d:%02d"):format(math.floor(left / 60), math.floor(left % 60))
    local dmg = ns.ExpectedDamage()
    if b.mode == "icons" then
        for _, t in ipairs(b.border) do t:SetShown(not low) end
        b.countText:SetText(clock or "")
        b.iconDmg:SetText(dmg and ("~" .. dmg) or "")
    else
        b.timeText:SetText(clock and ("|cffffd100" .. clock .. "|r") or "|cffff5050missing|r")
        b.dmgText:SetText(dmg and ("|cff99dd99~" .. dmg .. " dmg|r") or "")
    end
    return true
end

local function SizeAnchor(n)
    if InCombatLockdown() then return end
    n = math.max(n, 1)
    local w, h, gap = Cell()
    local g = Grow()
    if g == "left" or g == "right" then
        anchor:SetSize(n * w + (n - 1) * gap, h)
    else
        anchor:SetSize(w, n * h + (n - 1) * gap)
    end
end

-- Lays out buttons for units (secure work: out of combat only).
local function Place(units)
    for i, u in ipairs(units) do
        if i > MAX_BUTTONS then break end
        local b = Button(i)
        local mode = Mode()
        ApplyMode(b, mode)
        b.unit = u
        b:SetAttribute("unit", u)
        PlaceInCell(b, i)
        SetNameText(b, u)
        b:Show()
    end
    shown = math.min(#units, MAX_BUTTONS)
    for i = shown + 1, #buttons do buttons[i]:Hide() end
    SizeAnchor(ns.editing and math.max(shown, 3) or shown)
end

-------------------------------------------------------------------------------
--  Preview: sample entries in the current look, shown in Edit Mode and with
--  /thorny preview (or the Preview button in the options), so the look, the
--  grow direction and the position can be set without a group. Plain frames
--  (never cast); the real buttons are hidden meanwhile. Out of combat only.
-------------------------------------------------------------------------------
local SAMPLES = {
    { st = "missing" },                                       -- you
    { name = "Tankenstein", class = "WARRIOR", st = "low", left = 83 },
    { name = "Barkley", class = "PALADIN", st = "missing" },
}
local samples = {}      -- [i] = frame; [0] = the Tank Mode sample

function ns.Previewing()
    return (ns.preview or ns.editing) and true or false
end

local function SampleFrame(i)
    local b = samples[i]
    if b then return b end
    b = CreateFrame("Frame", nil, anchor)
    Decorate(b)
    samples[i] = b
    return b
end

local function PaintSample(b, i, s, mode)
    local key = mode .. Grow()
    if b.posKey ~= key then
        b.posKey = key
        ApplyMode(b, mode)
        PlaceInCell(b, i)
    end
    local name, class = s.name, s.class
    if not name then name, class = UnitName("player"), CLASS end
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    local r, g, bl = 1, 1, 1
    if c then r, g, bl = c.r, c.g, c.b end
    b.nameText:SetText(name); b.nameText:SetTextColor(r, g, bl)
    b.iconName:SetText(name); b.iconName:SetTextColor(r, g, bl)

    local clock = s.left and ("%d:%02d"):format(math.floor(s.left / 60), s.left % 60)
    local dmg = ns.ExpectedDamage() or BUFF.base[#BUFF.base]
    local extra = s.ask and ("ask " .. s.ask) or ("~" .. dmg .. " dmg")
    if mode == "icons" then
        for _, t in ipairs(b.border) do t:SetShown(s.st == "missing") end
        b.countText:SetText(clock or "")
        b.iconDmg:SetText(s.ask and "|cff66ccffask|r" or ("~" .. dmg))
    else
        b.timeText:SetText(clock and ("|cffffd100" .. clock .. "|r") or "|cffff5050missing|r")
        b.dmgText:SetText((s.ask and "|cff66ccff" or "|cff99dd99") .. extra .. "|r")
    end
    b:SetAlpha(1)
    b:Show()
end

local function ShowSamples()
    local mode = Mode()
    for i, s in ipairs(SAMPLES) do PaintSample(SampleFrame(i), i, s, mode) end
    -- Tank Mode's entry, where it would sit.
    if BUFF.key == "THORNS" and db.tankMode then
        PaintSample(SampleFrame(0), 0, { st = "missing", ask = "Barkley" }, mode)
    elseif samples[0] then
        samples[0]:Hide()
    end
    SizeAnchor(#SAMPLES)
    if ns.UpdateMover then ns.UpdateMover() end
end

-- How far the mover box reaches past the anchor's edges (left, top, right,
-- bottom): one more cell on the side opposite the growth while the Tank Mode
-- sample shows there.
function ns.MoverInsets()
    if not (samples[0] and samples[0]:IsShown()) then return 0, 0, 0, 0 end
    local w, h, gap = Cell()
    local g = Grow()
    if g == "up" then return 0, 0, 0, h + gap end
    if g == "right" then return w + gap, 0, 0, 0 end
    if g == "left" then return 0, 0, w + gap, 0 end
    return 0, h + gap, 0, 0
end

local function HideSamples()
    for _, b in pairs(samples) do b:Hide() end
end

-- Out of combat: only the members who need the buff.
local function Layout()
    if InCombatLockdown() or not anchor then return end
    if ns.RecalcDefer then ns.RecalcDefer() end
    if ns.Previewing() then
        if lastSig ~= "preview" then
            lastSig = "preview"
            Place({})
        end
        ShowSamples()
        return
    end
    HideSamples()
    wipe(needList)
    if Active() then
        for _, u in ipairs(BuildRoster()) do
            if Eligible(u) then
                local st = Status(u)
                if st == "missing" or st == "low" then needList[#needList + 1] = u end
            end
        end
    end
    local sig = table.concat(needList, ",")
    if sig ~= lastSig or rosterDirty then
        lastSig, rosterDirty = sig, false
        Place(needList)
    end
    for i = 1, shown do Paint(buttons[i]) end
end

-- Combat is starting: keep the buttons showing where they are and add one
-- for every other member after them, invisible until they need it.
local function PrepareCombat()
    if InCombatLockdown() or not anchor then return end
    -- Ready, not Active: a stronger caster may die or leave mid-fight, and
    -- then these buttons take over.
    if not Ready() then
        Place({})
        return
    end
    if ns.RecalcDefer then ns.RecalcDefer() end
    local list, seen = {}, {}
    for i = 1, shown do
        local u = buttons[i].unit
        list[#list + 1] = u; seen[u] = true
    end
    for _, u in ipairs(BuildRoster()) do
        if not seen[u] then list[#list + 1] = u end
    end
    Place(list)
    lastSig = nil
    for i = 1, shown do Paint(buttons[i]) end
end

-------------------------------------------------------------------------------
--  Tank whisper: you're marked as tank, your own buff is missing or low, and
--  a stronger caster in the group has it (so your buttons are left to them).
--  Whisper them once. Again only after the buff has been back up, and never
--  more than once a minute. Thorns only: the whisper goes to druids alone.
-------------------------------------------------------------------------------
local WHISPER_GAP = 60
local whisperedAt, whispered = -WHISPER_GAP, false

local function SendWhisper(msg, target)
    if C_ChatInfo and C_ChatInfo.SendChatMessage then
        return pcall(C_ChatInfo.SendChatMessage, msg, "WHISPER", nil, target)
    end
    if SendChatMessage then return pcall(SendChatMessage, msg, "WHISPER", nil, target) end
    return false
end

function ns.WhisperMessage()
    local m = type(db.whisperMsg) == "string" and strtrim(db.whisperMsg) or ""
    if m == "" then m = DEFAULTS.whisperMsg end
    return m
end

local function CheckTankWhisper()
    if not (BUFF.key == "THORNS" and db.whisperStronger and Ready() and IsTank("player")) then
        whispered = false
        return
    end
    local st = Status("player")
    if st == nil then return end -- can't read it: decide later
    if st ~= "missing" and st ~= "low" then
        whispered = false
        return
    end
    local target = ns.DeferTo and ns.DeferTo()
    if not target or whispered or GetTime() - whisperedAt < WHISPER_GAP then return end
    -- Druids only: check their class through their group unit.
    local unit = ns.PeerUnit and ns.PeerUnit(target)
    local class
    if unit then class = select(2, UnitClass(unit)) end
    if Secret(class) or class ~= "DRUID" then return end
    whispered, whisperedAt = true, GetTime()

    if SendWhisper(ns.WhisperMessage(), target) then
        Print("Asked " .. target .. " for " .. ns.SpellName() .. ".")
    end
end

-------------------------------------------------------------------------------
--  Tank Mode: you're marked as tank and MeSoThorny leaves Thorns to a
--  stronger druid, so you have no buttons. You still get an entry for
--  yourself while your Thorns is missing or low; clicking it whispers that
--  druid your Tank Whisper message.
--
--  It's a plain (not secure) button: it only whispers, never casts, so it can
--  be shown, hidden and retargeted in combat too. It sits just above the list
--  (Icons: just left of it).
-------------------------------------------------------------------------------
local askBtn
local ASK_GAP = 5
local askClickedAt = -ASK_GAP

-- The druid to ask, or nil when Tank Mode doesn't apply right now.
local function AskTarget()
    if BUFF.key ~= "THORNS" or not (db.tankMode and Ready() and IsTank("player")) then return nil end
    local target = ns.DeferTo and ns.DeferTo()
    if not target then return nil end
    local unit = ns.PeerUnit and ns.PeerUnit(target)
    local class
    if unit then class = select(2, UnitClass(unit)) end
    if Secret(class) or class ~= "DRUID" then return nil end
    return target
end

local function AskOnClick(self)
    local target = self.target
    if not target then return end
    if GetTime() - askClickedAt < ASK_GAP then
        Print("Already asked " .. target .. ".")
        return
    end
    askClickedAt = GetTime()
    if SendWhisper(ns.WhisperMessage(), target) then
        whispered, whisperedAt = true, GetTime() -- the automatic whisper won't repeat it
        Print("Asked " .. target .. " for " .. ns.SpellName() .. ".")
    end
end

local function AskOnEnter(self)
    if not self.target then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("MeSoThorny: Tank Mode", 0.4, 0.8, 0.4)
    GameTooltip:AddLine("Click: whisper " .. self.target .. ":", 1, 1, 1)
    GameTooltip:AddLine("\"" .. ns.WhisperMessage() .. "\"", 0.8, 0.8, 0.8, true)
    local mine = ns.ExpectedDamage()
    local theirs = ns.PeerDamage and ns.PeerDamage(self.target)
    if mine and theirs then
        GameTooltip:AddLine(("Their Thorns: about %d per hit. Yours: about %d."):format(theirs, mine),
            0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
end

local function PaintAsk()
    local target = AskTarget()
    local st, left
    if target then
        st, left = Status("player")
        if st == nil and askBtn then st = askBtn.status end -- unreadable: keep it
    end
    if not target or (st ~= "missing" and st ~= "low") then
        if askBtn then
            askBtn.target, askBtn.status = nil, nil
            askBtn:Hide()
        end
        return
    end

    if not askBtn then
        askBtn = CreateFrame("Button", "MeSoThornyAskButton", UIParent)
        askBtn:SetFrameStrata("MEDIUM")
        askBtn:RegisterForClicks("LeftButtonUp")
        Decorate(askBtn)
        askBtn:SetScript("OnClick", AskOnClick)
        askBtn:SetScript("OnEnter", AskOnEnter)
        askBtn:SetScript("OnLeave", GameTooltip_Hide)
    end
    askBtn.target, askBtn.status = target, st

    local mode = Mode()
    local key = mode .. Grow()
    if askBtn.posKey ~= key then
        askBtn.posKey = key
        ApplyMode(askBtn, mode)
        PlaceInCell(askBtn, 0) -- the cell before the first: opposite the growth
    end
    SetNameText(askBtn, "player")

    local low = st == "low" and left
    local clock = low and ("%d:%02d"):format(math.floor(left / 60), math.floor(left % 60))
    if mode == "icons" then
        for _, t in ipairs(askBtn.border) do t:SetShown(not low) end
        askBtn.countText:SetText(clock or "")
        askBtn.iconDmg:SetText("|cff66ccffask|r")
    else
        askBtn.timeText:SetText(clock and ("|cffffd100" .. clock .. "|r") or "|cffff5050missing|r")
        askBtn.dmgText:SetText("|cff66ccffask " .. target .. "|r")
    end
    askBtn:Show()
end

-- Repaints (in combat) or re-lays out (out of combat).
local function Update()
    if not anchor then return end
    if ns.RecalcDefer then ns.RecalcDefer() end
    CheckTankWhisper()
    PaintAsk()
    if InCombatLockdown() then
        for i = 1, shown do Paint(buttons[i]) end
    else
        Layout()
    end
end
ns.Update = Update

function ns.Refresh()
    lastSig = nil
    UpdateCanCast()
    Update()
end

-- The spell's name can arrive late (spell data loading): out of combat,
-- push it to every button.
local function SyncSpellAttribute()
    if InCombatLockdown() then return end
    local name = ns.SpellName()
    for _, b in ipairs(buttons) do b:SetAttribute("spell", name) end
end

-------------------------------------------------------------------------------
--  Position (Edit Mode moves the anchor; EditMode.lua)
-------------------------------------------------------------------------------
-- The anchor is pinned by the corner the buttons grow away from (grow down:
-- its top-left; up: bottom-left; left: top-right), so a growing list never
-- moves the first button.
function ns.SavePosition()
    local left, top, right, bottom = anchor:GetLeft(), anchor:GetTop(), anchor:GetRight(), anchor:GetBottom()
    if not (left and top) then return end
    local point = GROW_POINT[Grow()]
    local x, y
    if point == "TOPRIGHT" then
        x, y = right - UIParent:GetRight(), top - UIParent:GetTop()
    elseif point == "BOTTOMLEFT" then
        x, y = left - UIParent:GetLeft(), bottom - UIParent:GetBottom()
    else
        x, y = left - UIParent:GetLeft(), top - UIParent:GetTop()
    end
    db.position = { point = point, relPoint = point, x = x, y = y }
end

function ns.ApplyPosition()
    if InCombatLockdown() then return end
    local p = db.position
    anchor:ClearAllPoints()
    if type(p) == "table" and p.point then
        anchor:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
    else
        anchor:SetPoint("CENTER", UIParent, "CENTER", -300, 120)
    end
    -- Saved by an older version, the default, or another grow direction:
    -- re-pin by the current grow corner where the box is now.
    if not (type(p) == "table" and p.point == GROW_POINT[Grow()]) and anchor:GetLeft() then
        ns.SavePosition()
        anchor:ClearAllPoints()
        local q = db.position
        anchor:SetPoint(q.point, UIParent, q.relPoint, q.x, q.y)
    end
end

-- Grow direction changed: keep the box where it is, pinned by the new corner.
function ns.SetGrow()
    if InCombatLockdown() then return end
    ns.SavePosition()
    ns.ApplyPosition()
    ns.Refresh()
end

function ns.ResetPosition()
    if InCombatLockdown() then
        Print("Can't move the buttons in combat.")
        return
    end
    db.position = nil
    ns.ApplyPosition()
end

-------------------------------------------------------------------------------
--  Startup and events
-------------------------------------------------------------------------------
local queued = false
local function Queue()
    if queued then return end
    queued = true
    C_Timer.After(0.1, function()
        queued = false
        Update()
    end)
end

local function InitDB()
    if type(MeSoThornyDB) ~= "table" then MeSoThornyDB = {} end
    db = MeSoThornyDB
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
    ns.db = db
    ns.DEFAULTS = DEFAULTS
end

local function CreateAnchor()
    anchor = CreateFrame("Frame", "MeSoThornyAnchor", UIParent)
    anchor:SetSize(BUTTON_W, BUTTON_H)
    anchor:SetClampedToScreen(true)
    anchor:SetMovable(true)
    anchor:SetDontSavePosition(true)
    ns.anchor = anchor
    ns.ApplyPosition()
end

local events = CreateFrame("Frame")

local function Reg(event, unit)
    if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid(event) then return end
    if unit then events:RegisterUnitEvent(event, unit) else events:RegisterEvent(event) end
end

events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        events:UnregisterEvent("ADDON_LOADED")
        InitDB()
        CreateAnchor()
        if ns.InitEditMode then ns.InitEditMode() end
        if ns.RegisterSettings then ns.RegisterSettings() end

        Reg("PLAYER_LOGIN")
        Reg("PLAYER_ENTERING_WORLD")
        Reg("GROUP_ROSTER_UPDATE")
        Reg("UNIT_AURA")
        Reg("UNIT_CONNECTION")
        Reg("PLAYER_ROLES_ASSIGNED")
        Reg("PLAYER_REGEN_DISABLED")
        Reg("PLAYER_REGEN_ENABLED")
        Reg("SPELLS_CHANGED")
        Reg("LEARNED_SPELL_IN_SKILL_LINE")
        if BUFF.pet then
            Reg("UNIT_PET", "player")
            Reg("PET_BAR_UPDATE")
        end
        -- Time passes without events (the cutoff, range): repaint each second.
        C_Timer.NewTicker(1, function()
            if Ready() or shown > 0 then Update() end
        end)
        return
    end

    if event == "PLAYER_REGEN_DISABLED" then
        if ns.preview then -- combat ends the preview
            ns.preview = false
            if ns.UpdateMover then ns.UpdateMover() end
        end
        HideSamples()
        PrepareCombat()
    elseif event == "PLAYER_REGEN_ENABLED" then
        lastSig = nil
        rosterDirty = false
        UpdateCanCast()
        SyncSpellAttribute()
        Layout()
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" then
        rosterDirty = true
        Queue()
    elseif event == "UNIT_AURA" or event == "UNIT_CONNECTION" then
        if shown > 0 or not InCombatLockdown() then Queue() end
    else
        -- login, zoning, spells, pet changes
        if event == "PLAYER_LOGIN" then ns.ApplyPosition() end -- re-pin once the screen is sized
        UpdateCanCast()
        SyncSpellAttribute()
        Queue()
    end
end)

-------------------------------------------------------------------------------
--  Slash command
-------------------------------------------------------------------------------
SLASH_MESOTHORNY1 = "/mesothorny"
SLASH_MESOTHORNY2 = "/thorny"
SlashCmdList.MESOTHORNY = function(msg)
    local cmd = strtrim(msg or ""):lower()
    if cmd == "reset" then
        ns.ResetPosition()
        Print("Position reset.")
    elseif cmd == "message" or cmd:sub(1, 8) == "message " then
        if BUFF.key ~= "THORNS" then
            Print("The tank whisper is for Thorns only (druids).")
            return
        end
        local text = strtrim(strtrim(msg or ""):sub(8))
        if text:lower() == "reset" then
            db.whisperMsg = DEFAULTS.whisperMsg
        elseif text ~= "" then
            db.whisperMsg = text:sub(1, 255)
        end
        Print("Tank whisper: " .. ns.WhisperMessage())
    elseif cmd == "preview" then
        ns.SetPreview(not ns.preview)
    elseif cmd == "edit" then
        ns.OpenEditMode()
    elseif cmd == "toggle" then
        if ns.SetEnabled then ns.SetEnabled(not db.enabled) end
    elseif cmd == "debug" then
        Print(("class %s, spell %s, can cast %s, enabled %s, combat %s, buttons %d"):format(
            CLASS, ns.SpellName(), tostring(canCast), tostring(db.enabled),
            tostring(InCombatLockdown()), shown))
        if ns.PrintPeers then ns.PrintPeers() end
        for _, u in ipairs(BuildRoster()) do
            local st, left = Status(u)
            Print(("  %s %s: tank %s, eligible %s, %s%s"):format(u, tostring(UnitName(u)),
                tostring(IsTank(u)), tostring(Eligible(u)), tostring(st),
                left and (" (" .. math.floor(left) .. "s)") or ""))
        end
        local dmg, base, sp = ns.ExpectedDamage()
        if dmg then
            Print(("expected damage per hit: %d (base %d + %.2f x %d spell power)"):format(dmg, base, BUFF.coef, sp))
        end
    elseif cmd == "" or cmd == "options" then
        if ns.OpenOptions then ns.OpenOptions() end
    else
        Print("/thorny [options] | edit | preview | toggle | reset | message [text | reset] | debug")
    end
end

-- Who needs the buff right now (for the minimap tooltip).
function ns.NeedingNames(out)
    wipe(out)
    for _, u in ipairs(BuildRoster()) do
        if Eligible(u) then
            local st, left = Status(u)
            if st == "missing" or st == "low" then
                local name = UnitName(u)
                if Secret(name) then name = nil end
                out[#out + 1] = { name = name, left = left }
            end
        end
    end
    return out
end

-- Key Bindings > AddOns: clicks the top button.
BINDING_HEADER_MESOTHORNY = "MeSoThorny"
_G["BINDING_NAME_CLICK MeSoThornyButton1:LeftButton"] = "Buff the top member in the list"
