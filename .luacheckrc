-- luacheck config for MeSoThorny (WoW Forever, Interface 16001)
-- Run from this folder:  luacheck .
std = "lua51"
max_line_length = false
exclude_files = { ".luacheckrc", "Libs/" }

-- Globals this addon defines
globals = {
    "MeSoThornyDB",
    "BINDING_HEADER_MESOTHORNY",
    "BINDING_NAME_CLICK MeSoThornyButton1:LeftButton",
    "SLASH_MESOTHORNY1", "SLASH_MESOTHORNY2",
    "SlashCmdList",
    "MeSoThorny_OnAddonCompartmentClick",
}

-- WoW API and FrameXML globals the addon reads
read_globals = {
    "issecretvalue", "strtrim", "wipe", "hooksecurefunc",
    "C_Spell", "C_SpellBook", "C_Timer", "C_UnitAuras", "C_EventUtils", "Enum",
    "CreateFrame", "UIParent", "GameTooltip", "GameTooltip_Hide", "DEFAULT_CHAT_FRAME",
    "InCombatLockdown", "IsShiftKeyDown", "GetTime", "IsSpellKnown",
    "GetPetActionInfo", "NUM_PET_ACTION_SLOTS",
    "IsInRaid", "GetNumGroupMembers", "GetNumSubgroupMembers",
    "UnitClass", "UnitExists", "UnitName", "UnitIsPlayer", "UnitIsConnected",
    "UnitIsDeadOrGhost", "UnitIsUnit", "UnitInRange", "RAID_CLASS_COLORS",
    "EditModeManagerFrame", "SettingsPanel", "ShowUIPanel", "HideUIPanel",
    "Settings", "MinimalSliderWithSteppersMixin", "CreateSettingsButtonInitializer",
    "LibStub", "SendChatMessage", "strtrim", "UnitGroupRolesAssigned", "GetPartyAssignment",
    "C_ChatInfo", "Ambiguate", "strsplit", "GetUnitName", "IsInGroup",
    "LE_PARTY_CATEGORY_INSTANCE", "GetSpellBonusDamage",
}
