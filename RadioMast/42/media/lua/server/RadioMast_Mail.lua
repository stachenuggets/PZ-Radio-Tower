require "RadioMast_Config"
require "RadioMast_Server"

-- Mast mailboxes. Messages live in server-only mod data (never broadcast to clients); a client
-- only receives the inbox of a mast it is standing at, and only if it may read it.
--
-- Masts are known to clients only by a random id and a name chosen by their builder. Nothing
-- sent to a client contains coordinates: the one request that does (the player clicking a mast
-- right next to them) is answered with ids only.

local MAILDATA = "RadioMastMail"      -- mast id -> { messages... }
local MAX_MESSAGES = 50
local MAX_TEXT = 500
local MAX_NAME = 24
local REACH = 6                      -- tiles from the mast to use it

local Core = RadioMast.Core

local function mail()
    return ModData.getOrCreate(MAILDATA)
end

local function log(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    print("[RadioMast] " .. table.concat(parts, " "))
end

local function reply(player, cmd, args)
    if cmd == "problem" then log("->", player:getUsername(), "problem:", args and args.msg) end
    if isServer() then
        sendServerCommand(player, "RadioMast", cmd, args or {})
    else
        -- singleplayer: server and client share a process and sendServerCommand does nothing
        triggerEvent("OnServerCommand", "RadioMast", cmd, args or {})
    end
end

local function now()
    return getGameTime():getWorldAgeHours()
end

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function factionOf(player)
    local f = Faction.getPlayerFaction(player)
    return f and f:getName() or nil
end

local function isStaff(player)
    local lvl = player.getAccessLevel and player:getAccessLevel()
    return lvl ~= nil and lvl ~= "" and string.lower(lvl) ~= "none"
end

-- a mast belongs to the faction of whoever built it (or to that player alone when they had none)
local function canRead(m, player)
    if isStaff(player) then return true end
    if m.faction then return factionOf(player) == m.faction end
    return m.owner == nil or m.owner == player:getUsername()
end

local function near(m, player)
    return IsoUtils.DistanceTo(player:getX(), player:getY(), m.x + 0.5, m.y + 0.5) <= REACH
        and player:getZ() == m.z
end

-- ---------- ids ----------

local function ensureId(m)
    if not m.id then
        local taken = {}
        for _, o in pairs(Core.masts()) do if o.id then taken[o.id] = true end end
        repeat
            m.id = string.format("m%08x%08x", ZombRand(2147483647), ZombRand(2147483647))
        until not taken[m.id]
    end
    return m.id
end

local function byId(id)
    if type(id) ~= "string" then return nil end
    for _, m in pairs(Core.masts()) do
        if ensureId(m) == id then return m end
    end
end

-- a mast the player may use: it exists, is close, is loaded and powered
local function usable(player, m)
    if not m then reply(player, "problem", { msg = "That mast no longer exists." }) return end
    if not near(m, player) then reply(player, "problem", { msg = "I need to be next to the mast." }) return end
    local sq = getCell():getGridSquare(m.x, m.y, m.z)
    local obj = sq and Core.findMast(sq)
    if not obj then log("no mast object at", m.x, m.y, m.z) return end
    if not Core.mastPowered(obj, sq) then reply(player, "problem", { msg = "The mast has no power." }) return end
    return m
end

-- ---------- mailbox state ----------

-- unread = delivered and not yet read; drives the red screen
local function recount(m)
    local n = 0
    for _, msg in ipairs(mail()[ensureId(m)] or {}) do
        if msg.d and not msg.read then n = n + 1 end
    end
    m.unread = n
    local sq = getCell():getGridSquare(m.x, m.y, m.z)
    local obj = sq and Core.findMast(sq)
    if obj then Core.setAlert(obj, n > 0 and m.on == true) end
end

local function onlinePlayers()
    local out = {}
    if isServer() then
        local list = getOnlinePlayers()
        for i = 0, list:size() - 1 do out[#out + 1] = list:get(i) end
    else
        for i = 0, getNumActivePlayers() - 1 do
            local p = getSpecificPlayer(i)
            if p then out[#out + 1] = p end
        end
    end
    return out
end

-- tell the players close to a mast that mail arrived
local function announce(m)
    for _, p in ipairs(onlinePlayers()) do
        if IsoUtils.DistanceTo(p:getX(), p:getY(), m.x + 0.5, m.y + 0.5) <= 25 then
            reply(p, "alert", { name = m.name or "Radio mast" })
        end
    end
end

-- every mast as a client may see it: id, name, faction, whether it answers. No position.
local function mastList()
    local out = {}
    for _, m in pairs(Core.masts()) do
        out[#out + 1] = { key = ensureId(m), name = m.name or "Unnamed mast", faction = m.faction or "", on = m.on == true }
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function sendInbox(player, m, markRead)
    local id = ensureId(m)
    local readable = canRead(m, player)
    local msgs = {}
    if readable then
        for _, msg in ipairs(mail()[id] or {}) do
            if msg.d then
                msgs[#msgs + 1] = { id = msg.id, from = msg.from, fromKey = msg.fromKey, sender = msg.sender,
                                    faction = msg.faction or "", t = msg.t, d = msg.d, text = msg.text,
                                    new = not msg.read }
                if markRead then msg.read = true end
            end
        end
        if markRead then recount(m) end
    end
    reply(player, "inbox", { key = id, name = m.name or "Unnamed mast", faction = m.faction or "",
                             canRead = readable, messages = msgs, masts = mastList() })
end

-- ---------- commands ----------

local function onClientCommand(module, command, player, args)
    if module ~= "RadioMast" or type(args) ~= "table" then return end

    if command == "open" then
        -- the only request that carries a position: the player's own click on a mast beside them
        local m = type(args.key) == "string" and Core.masts()[args.key] or nil
        m = usable(player, m)
        if m then sendInbox(player, m, true) end

    elseif command == "send" then
        local from = usable(player, byId(args.from))
        if not from then return end
        local to = byId(args.to)
        local text = type(args.text) == "string" and trim(args.text) or ""
        if not to or to == from then reply(player, "problem", { msg = "Pick another mast to send to." }) return end
        if text == "" then reply(player, "problem", { msg = "The message is empty." }) return end
        local toId = ensureId(to)
        local box = mail()[toId] or {}
        mail()[toId] = box
        to.seq = (to.seq or 0) + 1
        local online = to.on == true
        box[#box + 1] = {
            id = to.seq, from = from.name or "Unnamed mast", fromKey = ensureId(from),
            sender = player:getUsername(), faction = factionOf(player),
            t = now(), d = online and now() or nil, read = false, text = string.sub(text, 1, MAX_TEXT),
        }
        while #box > MAX_MESSAGES do table.remove(box, 1) end
        if online then
            recount(to)
            announce(to)
        end
        reply(player, "sent", { to = to.name or "that mast", queued = not online })

    elseif command == "delete" then
        local m = usable(player, byId(args.key))
        if not m then return end
        if not canRead(m, player) then reply(player, "problem", { msg = "This mast's messages are private." }) return end
        local box = mail()[ensureId(m)] or {}
        for i = #box, 1, -1 do
            if box[i].id == args.id then table.remove(box, i) end
        end
        recount(m)
        sendInbox(player, m, false)

    elseif command == "rename" then
        local m = usable(player, byId(args.key))
        if not m then return end
        if not canRead(m, player) then reply(player, "problem", { msg = "This isn't my mast." }) return end
        local name = type(args.name) == "string" and string.sub(trim(args.name), 1, MAX_NAME) or ""
        if name ~= "" then m.name = name end
        sendInbox(player, m, false)
    end
end

Events.OnClientCommand.Add(onClientCommand)

-- queued messages are delivered once their destination mast is powered
Events.EveryOneMinute.Add(function()
    for _, m in pairs(Core.masts()) do
        if m.on == true then
            local delivered = false
            for _, msg in ipairs(mail()[ensureId(m)] or {}) do
                if not msg.d then
                    msg.d = now()
                    delivered = true
                end
            end
            if delivered then
                recount(m)
                announce(m)
            end
        end
    end
end)

-- a mast that is gone takes its messages with it
function RadioMast.onMastRemoved(m)
    if m.id then mail()[m.id] = nil end
end
