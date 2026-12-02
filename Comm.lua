-------------------------------------------------------------------------------
--  MeSoThorny - group communication
--
--  Every MeSoThorny user in the group tells the others how strong their buff
--  is. Only the strongest caster gets the buttons; everyone else of the same
--  buff stands by. Druids are compared with druids (Thorns), warlocks with
--  warlocks (Fire Shield).
--
--  Strength = the rank's base damage per hit + BUFF.coef x the caster's spell
--  power in the buff's school (Nature for Thorns, Fire for Fire Shield). The
--  game doesn't expose spell coefficients: Thorns' 6% is community-measured
--  on Forever; Fire Shield's 6% is an ASSUMPTION (unmeasured, taken to
--  match Thorns; BUFF.coefAssumed). Everyone computes every
--  score from the sent rank and spell power, so a later change to the
--  coefficient only needs everyone on the same version.
--  Ties go to the alphabetically first name, so exactly one caster wins.
--
--  A stronger caster is only deferred to while they are in the group, online,
--  alive, have the option on and have been heard from in the last few
--  minutes. When that stops (they die, leave, disconnect or dismiss the Imp),
--  the next strongest takes over. In combat that works too: buttons are laid
--  out for every member when combat starts, so they can appear later.
--
--  Messages (prefix "MeSoThorny", to PARTY / RAID / INSTANCE_CHAT):
--    S|1|<buff key>|<ready 0/1>|<rank index>|<spell power>   my state
--    R|1                                                      please send yours
-------------------------------------------------------------------------------
local _, ns = ...
local BUFF = ns.BUFF
if not BUFF then return end

local PREFIX = "MeSoThorny"
local VERSION = "1"
local COEF = BUFF.coef
local STALE = 190       -- seconds of silence before a caster is forgotten
local HEARTBEAT = 60    -- resend at least this often while grouped

local peers = {}        -- [name] = { ready, rank, sp, seen }
local nameToUnit = {}   -- [name as Ambiguate(...,"none") gives it] = unit
local deferTo           -- the stronger caster's name, or nil
local lastMsg, lastSentAt = nil, 0

local function Secret(v)
    return issecretvalue ~= nil and issecretvalue(v)
end

-- Hundredths, so equal strengths compare equal.
local function Score(rank, sp)
    local base = BUFF.base[rank or 0] or 0
    return math.floor((base + COEF * (sp or 0)) * 100 + 0.5)
end
ns.Score = Score

local function MySP()
    if not GetSpellBonusDamage then return 0 end
    local ok, v = pcall(GetSpellBonusDamage, BUFF.school)
    if ok and type(v) == "number" and not Secret(v) then return math.floor(v) end
    return 0
end
ns.MySP = MySP

local function MyName()
    return UnitName("player")
end

local function Channel()
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
    return nil
end

local function Send(msg)
    local ch = Channel()
    if not ch then return false end
    local ok = pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, ch)
    return ok
end

local function StateMsg()
    -- Ready even with "leave it to a stronger caster" off: such a caster
    -- buffs regardless, so weaker ones can still leave it to them.
    local ready = ns.Ready()
    return ("S|%s|%s|%d|%d|%d"):format(VERSION, BUFF.key, ready and 1 or 0,
        ns.MyRank() or 0, MySP())
end

-- Sends my state when it changed, or always with force.
local function SendState(force)
    if not ns.db or not Channel() then return end
    local msg = StateMsg()
    if not force and msg == lastMsg then return end
    if Send(msg) then lastMsg, lastSentAt = msg, GetTime() end
end

-- A short random wait, so a whole raid doesn't answer at once.
local sendPending, forceNext = false, false
local function QueueSend(force)
    if force then forceNext = true end
    if sendPending then return end
    sendPending = true
    C_Timer.After(1 + math.random() * 2, function()
        sendPending = false
        local f = forceNext
        forceNext = false
        SendState(f)
    end)
end

-------------------------------------------------------------------------------
--  Who to leave it to
-------------------------------------------------------------------------------
local function GroupUnits()
    local list = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do list[#list + 1] = "raid" .. i end
    else
        for i = 1, GetNumSubgroupMembers() do list[#list + 1] = "party" .. i end
    end
    return list
end

-- Names can read secret in combat: then the last map is kept.
local function RebuildNames()
    local fresh = {}
    for _, u in ipairs(GroupUnits()) do
        local n = GetUnitName(u, true)
        if Secret(n) then return end
        if n then fresh[n] = u end
    end
    nameToUnit = fresh
    for name in pairs(peers) do
        if not fresh[name] then peers[name] = nil end -- left the group
    end
end

-- Could this caster buff people right now. A check that reads secret
-- counts as "yes".
local function Usable(name, p)
    if not p.ready or GetTime() - p.seen > STALE then return false end
    local u = nameToUnit[name]
    if not u or not UnitExists(u) then return false end
    local online = UnitIsConnected(u)
    if not Secret(online) and not online then return false end
    local dead = UnitIsDeadOrGhost(u)
    if not Secret(dead) and dead then return false end
    return true
end

function ns.RecalcDefer()
    deferTo = nil
    if not (ns.db and ns.db.defer and ns.Ready()) then return end
    local me = MyName()
    local mine = Score(ns.MyRank(), MySP())
    local best, bestScore
    for name, p in pairs(peers) do
        if Usable(name, p) then
            local sc = Score(p.rank, p.sp)
            if sc > mine or (sc == mine and name < me) then
                if not best or sc > bestScore or (sc == bestScore and name < best) then
                    best, bestScore = name, sc
                end
            end
        end
    end
    deferTo = best
end

function ns.DeferTo() return deferTo end

-- A caster's group unit, when known.
function ns.PeerUnit(name) return nameToUnit[name] end

-- A caster's expected damage per hit, from what they last sent.
function ns.PeerDamage(name)
    local p = peers[name]
    if not p then return nil end
    return math.floor(Score(p.rank, p.sp) / 100 + 0.5)
end

-- For /thorny debug.
function ns.PrintPeers()
    ns.Print(("you: rank %s, spell power %d, strength %.2f"):format(
        tostring(ns.MyRank()), MySP(), Score(ns.MyRank(), MySP()) / 100))
    local any = false
    for name, p in pairs(peers) do
        any = true
        ns.Print(("  %s: rank %d, spell power %d, strength %.2f, %s, heard %ds ago, unit %s"):format(
            name, p.rank, p.sp, Score(p.rank, p.sp) / 100, p.ready and "ready" or "off",
            math.floor(GetTime() - p.seen), tostring(nameToUnit[name])))
    end
    if not any then ns.Print("  no other MeSoThorny " .. ns.SpellName() .. " casters heard") end
    ns.Print("leaving it to: " .. tostring(deferTo))
end

-------------------------------------------------------------------------------
--  Events
-------------------------------------------------------------------------------
function ns.OnCasterChanged()
    if ns.db then QueueSend(false) end
end

local wasGrouped = false
local function OnGroupChanged()
    RebuildNames()
    local grouped = Channel() ~= nil
    if grouped and not wasGrouped then
        Send("R|" .. VERSION) -- just joined: ask everyone for their state
        QueueSend(true)
    elseif grouped then
        QueueSend(false)
    else
        wipe(peers)
        lastMsg = nil
    end
    wasGrouped = grouped
    if ns.Update then ns.Update() end
end

local f = CreateFrame("Frame")
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
end
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("GROUP_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(_, event, prefix, text, _, sender)
    if not ns.db then return end
    if event == "CHAT_MSG_ADDON" then
        if prefix ~= PREFIX or Secret(text) or Secret(sender) or type(text) ~= "string" then return end
        local name = Ambiguate(sender, "none")
        if name == MyName() then return end
        local kind, ver, key, ready, rank, sp = strsplit("|", text)
        if ver ~= VERSION then return end
        if kind == "R" then
            QueueSend(true)
        elseif kind == "S" and key == BUFF.key then
            if not nameToUnit[name] then RebuildNames() end
            peers[name] = { ready = ready == "1", rank = tonumber(rank) or 0,
                sp = tonumber(sp) or 0, seen = GetTime() }
            if ns.Update then ns.Update() end
        end
    elseif event == "GROUP_ROSTER_UPDATE" then
        OnGroupChanged()
    else -- PLAYER_ENTERING_WORLD: login, reload, zoning
        wasGrouped = false
        C_Timer.After(3, OnGroupChanged)
    end
end)

-- Spell power changes with gear and buffs without an event worth watching:
-- check every 10 s, send when it changed, and at least once a minute.
C_Timer.NewTicker(10, function()
    if not ns.db or not Channel() then return end
    SendState(GetTime() - lastSentAt >= HEARTBEAT)
end)
