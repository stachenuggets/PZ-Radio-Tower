-- The server is authoritative for identity, faction membership and tuning.
require "RadioMast_Config"

local function network()
    return ModData.getOrCreate("RadioMastNetwork")
end

function RadioMast.ensureStation(m)
    if m.id and m.callsign then return m.id end
    local taken = {}
    for _, other in pairs(RadioMast.Core.masts()) do
        if other.id then taken[other.id] = true end
        if other.callsign then taken[other.callsign] = true end
    end
    if not m.id then
        repeat
            m.id = string.format("m%08x%08x", ZombRand(2147483647), ZombRand(2147483647))
        until not taken[m.id]
    end
    if not m.callsign then
        local data = network()
        repeat
            data.stationNumber = (data.stationNumber or 0) + 1
            m.callsign = string.format("KNOX-%02d", data.stationNumber)
        until not taken[m.callsign]
    end
    return m.id
end

function RadioMast.isStaff(player)
    local lvl = string.lower(player.getAccessLevel and player:getAccessLevel() or "")
    if lvl == "admin" or lvl == "moderator" then return true end
    return not isServer() and not isClient() and getDebug() == true
end

-- Explicit grants on faction towers only apply while still in that faction.
-- The founder, faction leader and staff always retain a route to recovery.
local rank = {blocked = 0, reader = 1, operator = 2, editor = 3, manager = 4}
function RadioMast.permissions(m, player)
    local username = player:getUsername()
    local same = m.faction ~= nil and RadioMast.Core.factionNameOf(player) == m.faction
    local faction = same and Faction.getPlayerFaction(player)
    local staff = RadioMast.isStaff(player)
    local grant = (staff and (not m.faction or same)) or (m.owner == username and (not m.faction or same))
        or (faction and faction:getOwner() == username) or false
    local role = m.roles and m.roles[username]
    local level = 0
    if grant or staff then
        level = 4
    elseif role == "blocked" then
        level = 0
    elseif role and (not m.faction or same) then
        level = rank[role] or 0
    elseif same or (not m.faction and not m.owner) then
        level = 2
    end
    local guest = not role and level == 0 and RadioMast.opt("AllowGuestSend")
    return { read=level>=1, send=level>=2 or guest==true, rename=level>=3,
             service=level>=3, manage=level>=4, grant=grant }
end

-- A recurring job can run while its creator is disconnected. Look up the
-- server's current roster by name instead of trusting the captured role.
function RadioMast.canSchedule(m, username)
    if m.faction then
        local faction = Faction.getFaction(m.faction)
        if not faction then return false end
        if faction:isOwner(username) then return true end
        if not faction:isMember(username) then return false end
    end
    return m.owner == username or (m.roles and m.roles[username] == "manager") or false
end

function RadioMast.setRole(m, username, role)
    if type(username) ~= "string" or username == "" or #username > 64 or username == m.owner
        or (not rank[role] and role ~= "default") then return false end
    m.roles = m.roles or {}
    if role == "default" then m.roles[username] = nil else m.roles[username] = role end
    -- Revoke recurring jobs together with a manager's role.
    if role ~= "manager" then
        local jobs = m.schedules or {}
        for i = #jobs, 1, -1 do
            if jobs[i].sender == username then table.remove(jobs, i) end
        end
    end
    return true
end

function RadioMast.factionFrequency(faction)
    if not faction then return nil end
    local data = network()
    local freq = data.channels and data.channels[faction] or RadioMast.opt("FactionFrequency")
    if freq == RadioMast.opt("NetworkFrequency") then
        freq = freq > 499000 and freq - 1000 or freq + 1000
    end
    return freq
end

function RadioMast.setFactionFrequency(faction, freq)
    if not faction or type(freq) ~= "number" or freq % 1 ~= 0 or freq < 10000 or freq > 500000
        or freq == RadioMast.opt("NetworkFrequency") then return false end
    local data = network()
    data.channels = data.channels or {}
    data.channels[faction] = freq
    return true
end

-- Bound the history and keep private message text out of staff logs.
function RadioMast.audit(player, action, target, count)
    local data = network()
    data.audit = data.audit or {}
    local rows = data.audit
    rows[#rows+1] = {t=RadioMast.Core.now(), actor=player:getUsername(),
                     action=action, target=target or "", count=count or 0}
    while #rows > 100 do table.remove(rows, 1) end
end

function RadioMast.auditLog()
    return network().audit or {}
end
