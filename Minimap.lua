-------------------------------------------------------------------------------
--  MeSoThorny - minimap button: a LibDataBroker launcher shown through
--  LibDBIcon (both embedded in Libs), so button-collector addons pick it up.
--    Click        open the options
--    Shift-click  list who needs the buff in chat
--    Right-click  turn the reminders on or off
-------------------------------------------------------------------------------
local ADDON, ns = ...

local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
local DBIcon = LibStub and LibStub("LibDBIcon-1.0", true)

-- Minimap addon compartment (## AddonCompartmentFunc in the TOC).
function MeSoThorny_OnAddonCompartmentClick()
    if ns.OpenOptions then ns.OpenOptions() end
end

if not ns.BUFF then return end

local function MinimapDB()
    local db = ns.db
    if type(db.minimap) ~= "table" then db.minimap = {} end
    db.minimap.hide = not db.showMinimap
    return db.minimap
end

function ns.SetMinimapShown(show)
    MinimapDB().hide = not show
    if not DBIcon then return end
    if show then DBIcon:Show(ADDON) else DBIcon:Hide(ADDON) end
end

local scratch = {}
local function FormatLeft(left)
    if not left then return "|cffff5050missing|r" end
    return ("|cffffd100%d:%02d|r"):format(math.floor(left / 60), math.floor(left % 60))
end

local function OnTooltipShow(tt)
    local db = ns.db
    tt:AddLine("MeSoThorny", 0.4, 0.8, 0.4)
    local spell = ns.SpellName()
    if not db.enabled then
        tt:AddLine("Reminders are off.", 0.6, 0.6, 0.6)
    elseif ns.DeferTo() then
        tt:AddLine("Leaving " .. spell .. " to " .. ns.DeferTo() .. ", who casts a stronger one.", 0.6, 1, 0.6)
    elseif not ns.CanCast() then
        tt:AddLine(ns.BUFF.pet and ("Summon your Imp to cast " .. spell .. ".")
            or ("You don't know " .. spell .. " yet."), 1, 0.5, 0.25)
    else
        local list = ns.NeedingNames(scratch)
        if #list == 0 then
            tt:AddLine("Everyone has " .. spell .. ".", 0.6, 1, 0.6)
        else
            tt:AddLine("Needs " .. spell .. ":", 0.8, 0.8, 0.8)
            for i, e in ipairs(list) do
                if i > 10 then
                    tt:AddLine(("  ...and %d more"):format(#list - 10), 0.6, 0.6, 0.6)
                    break
                end
                tt:AddDoubleLine("  " .. tostring(e.name or "?"), FormatLeft(e.left), 1, 1, 1)
            end
        end
    end
    tt:AddLine(" ")
    tt:AddLine("Click: options", 0, 0.8, 1)
    tt:AddLine("Shift-click: list who needs " .. spell .. " in chat", 0, 0.8, 1)
    tt:AddLine("Right-click: turn reminders " .. (db.enabled and "off" or "on"), 0, 0.8, 1)
    tt:AddLine("Drag: move this button", 0, 0.8, 1)
end

local function ListInChat()
    local spell = ns.SpellName()
    local list = ns.NeedingNames(scratch)
    if #list == 0 then
        ns.Print("Everyone has " .. spell .. ".")
        return
    end
    local names = {}
    for i, e in ipairs(list) do names[i] = tostring(e.name or "?") end
    ns.Print("Needs " .. spell .. ": " .. table.concat(names, ", "))
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
    if not (LDB and DBIcon and ns.db) then return end
    local launcher = LDB:NewDataObject(ADDON, {
        type = "launcher",
        text = ADDON,
        icon = ns.SpellIcon(),
        OnClick = function(_, button)
            if button == "RightButton" then
                ns.SetEnabled(not ns.db.enabled)
            elseif IsShiftKeyDown() then
                ListInChat()
            else
                ns.OpenOptions()
            end
        end,
        OnTooltipShow = OnTooltipShow,
    })
    DBIcon:Register(ADDON, launcher, MinimapDB())
end)
