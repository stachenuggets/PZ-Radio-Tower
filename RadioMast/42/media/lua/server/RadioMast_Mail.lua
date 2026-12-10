require "RadioMast_Config"
require "RadioMast_Server"

-- Tower mailboxes. Messages live in server-only mod data (never broadcast to clients); a client
-- only receives the inbox of a tower it is standing at, and only if it may read it.
--
-- Towers are known to clients only by a random id and a name chosen by their builder. Nothing
-- sent to a client contains coordinates, except to staff using the admin window. Text shown to
-- players is sent as translation keys, so each client reads it in its own language.

local MAILDATA = "RadioMastMail"      -- tower id -> { messages... }
local MAX_TEXT = 500
local MAX_NAME = 24
local REACH = 6                      -- tiles from the tower to use it
local REPAIR_STEP = 25               -- condition restored by one repair
local K = "IGUI_RadioMast_"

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
    if isServer() then
        sendServerCommand(player, "RadioMast", cmd, args or {})
    else
        -- singleplayer: server and client share a process and sendServerCommand does nothing
        triggerEvent("OnServerCommand", "RadioMast", cmd, args or {})
    end
end

-- a refusal, as a translation key (+ up to two arguments) for the client to show
local function problem(player, key, a1, a2)
    log("->", player:getUsername(), "refused:", key)
    reply(player, "problem", { k = K .. key, a1 = a1, a2 = a2 })
end

local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function factionOf(player)
    return Core.factionNameOf(player)
end

local function isStaff(player)
    local lvl = player.getAccessLevel and player:getAccessLevel()
    if lvl ~= nil and lvl ~= "" and string.lower(lvl) ~= "none" then return true end
    return not isServer() and not isClient() and getDebug() == true   -- singleplayer debug mode
end

-- a tower belongs to the faction of whoever built it (or to that player alone when they had none)
local function canRead(m, player)
    if isStaff(player) then return true end
    if m.faction then return factionOf(player) == m.faction end
    return m.owner == nil or m.owner == player:getUsername()
end

local function near(m, player)
    return IsoUtils.DistanceTo(player:getX(), player:getY(), m.x + 0.5, m.y + 0.5) <= REACH
        and player:getZ() == m.z
end

local function now()
    return Core.now()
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
        if not m.gone and ensureId(m) == id then return m end
    end
end

-- the tower the player clicked, by position: the one request that carries coordinates, and only
-- for a tower right beside the player
local function byPosition(args)
    local m = type(args.key) == "string" and Core.masts()[args.key] or nil
    if m and not m.gone then return m end
end

-- a tower the player can reach and that is standing (powered or not)
local function reachable(player, m)
    if not m or m.gone then problem(player, "Problem_NoTower") return end
    if not near(m, player) then problem(player, "Problem_TooFar") return end
    local sq = getCell():getGridSquare(m.x, m.y, m.z)
    local obj = sq and Core.findMast(sq)
    if not obj then return end
    return m, obj, sq
end

-- a tower the player can use: reachable, working and powered
local function usable(player, m)
    local m2, obj, sq = reachable(player, m)
    if not m2 then return end
    local ok, why = Core.mastPowered(obj, sq, m2)
    if not ok then problem(player, why == "broken" and "Problem_Broken" or "Problem_NoPower") return end
    return m2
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

-- tell the players close to a tower that mail arrived (they hear a chime and see a note)
local function announce(m)
    for _, p in ipairs(Core.onlinePlayers()) do
        if IsoUtils.DistanceTo(p:getX(), p:getY(), m.x + 0.5, m.y + 0.5) <= 25 then
            reply(p, "alert", { name = m.name or "" })
        end
    end
end

-- every tower as a client may see it: id, name, faction, whether it answers. No position.
local function mastList()
    local out = {}
    for _, m in pairs(Core.masts()) do
        if not m.gone then
            out[#out + 1] = { key = ensureId(m), name = m.name or "", faction = m.faction or "", on = m.on == true }
        end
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
                                    chan = msg.chan or "", new = not msg.read }
                if markRead then msg.read = true end
            end
        end
        if markRead then recount(m) end
    end
    reply(player, "inbox", { key = id, name = m.name or "", faction = m.faction or "", canRead = readable,
                             messages = msgs, masts = mastList(),
                             cond = math.floor(m.cond or 100), wears = RadioMast.opt("WearDays") > 0 })
end

-- ---------- sending ----------

-- store a message in a tower's mailbox; it is delivered at once if that tower has power, otherwise
-- it waits and is delivered when the tower comes back on
local function deliver(from, player, to, text, chan)
    local box = mail()[ensureId(to)] or {}
    mail()[ensureId(to)] = box
    to.seq = (to.seq or 0) + 1
    local online = to.on == true
    box[#box + 1] = {
        id = to.seq, from = from.name or "", fromKey = ensureId(from),
        sender = player:getUsername(), faction = factionOf(player), chan = chan,
        t = now(), d = online and now() or nil, read = false, text = text,
    }
    while #box > RadioMast.opt("MaxMessages") do table.remove(box, 1) end
    if online then
        recount(to)
        announce(to)
    end
    return online
end

local function hasTunedRadio(inv, freq)
    local items = inv:getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local dd = it.getDeviceData and it:getDeviceData()
        if dd and dd:getIsTurnedOn() and dd:getIsTwoWay() and dd:getChannel() == freq then return true end
        if instanceof(it, "InventoryContainer") and hasTunedRadio(it:getInventory(), freq) then return true end
    end
    return false
end

-- general-channel messages are public: anyone near a powered tower who carries a turned-on
-- two-way radio tuned to the network frequency hears them as radio chatter
local function announceNet(from, sender, text)
    local freq = RadioMast.opt("NetworkFrequency")
    for _, p in ipairs(Core.onlinePlayers()) do
        if Core.nearTower(p:getX(), p:getY()) and hasTunedRadio(p:getInventory(), freq) then
            reply(p, "net", { tower = from.name or "", who = sender:getUsername(), text = text })
        end
    end
end

local function hasScrewdriver(inv)
    local ok, it = pcall(function() return inv:getFirstTagRecurse(ItemTag.SCREWDRIVER) end)
    if ok and it then return it end
    return inv:getFirstTypeRecurse("Base.Screwdriver")
end

local function consume(item)
    item:getContainer():Remove(item)
    sendRemoveItemFromContainer(item:getContainer(), item)
end

-- ---------- admin ----------

local function adminList(player)
    local out = {}
    for _, m in pairs(Core.masts()) do
        out[#out + 1] = { id = ensureId(m), name = m.name or "", faction = m.faction or "", owner = m.owner or "",
                          on = m.on == true, unread = m.unread or 0, count = #(mail()[ensureId(m)] or {}),
                          cond = math.floor(m.cond or 100), gone = m.gone ~= nil, x = m.x, y = m.y, z = m.z }
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    reply(player, "adminlist", { towers = out })
end

local function adminTower(id)
    if type(id) ~= "string" then return nil end
    for _, m in pairs(Core.masts()) do
        if ensureId(m) == id then return m end
    end
end

-- ---------- commands ----------

local function onClientCommand(module, command, player, args)
    if module ~= "RadioMast" then return end
    if type(args) ~= "table" then args = {} end   -- an empty table can arrive as nil in singleplayer

    if command == "open" then
        local m = usable(player, byPosition(args))
        if m then sendInbox(player, m, true) end

    elseif command == "send" then
        local from = usable(player, byId(args.from))
        if not from then return end
        local text = type(args.text) == "string" and trim(args.text) or ""
        if text == "" then problem(player, "Problem_EmptyMessage") return end
        text = string.sub(text, 1, MAX_TEXT)

        local targets, chan = {}, ""
        local to = type(args.to) == "string" and args.to or ""
        if to == "*" then
            chan = "general"
            for _, m in pairs(Core.masts()) do
                if not m.gone and m ~= from then targets[#targets + 1] = m end
            end
        elseif string.sub(to, 1, 2) == "f:" then
            chan = "faction"
            local fac = string.sub(to, 3)
            for _, m in pairs(Core.masts()) do
                if not m.gone and m ~= from and m.faction == fac then targets[#targets + 1] = m end
            end
        else
            local one = byId(to)
            if not one or one == from then problem(player, "Problem_PickOther") return end
            targets[1] = one
        end
        if #targets == 0 then problem(player, "Problem_NoRecipients") return end

        local queued = 0
        for _, t in ipairs(targets) do
            if not deliver(from, player, t, text, chan) then queued = queued + 1 end
        end
        if chan == "general" then announceNet(from, player, text) end
        reply(player, "sent", { to = #targets == 1 and (targets[1].name or "") or "", count = #targets, queued = queued })

    elseif command == "delete" then
        local m = usable(player, byId(args.key))
        if not m then return end
        if not canRead(m, player) then problem(player, "Problem_Private") return end
        local box = mail()[ensureId(m)] or {}
        for i = #box, 1, -1 do
            if box[i].id == args.id then table.remove(box, i) end
        end
        recount(m)
        sendInbox(player, m, false)

    elseif command == "rename" then
        local m = usable(player, byId(args.key))
        if not m then return end
        if not canRead(m, player) then problem(player, "Problem_NotMine") return end
        local name = type(args.name) == "string" and string.sub(trim(args.name), 1, MAX_NAME) or ""
        if name ~= "" then m.name = name end
        sendInbox(player, m, false)

    elseif command == "repair" then
        local m = reachable(player, byPosition(args))
        if not m then return end
        if (m.cond or 100) >= 99.5 then problem(player, "Problem_FullCondition") return end
        if player:getPerkLevel(Perks.Electricity) < 2 then problem(player, "Problem_NeedSkill", 2) return end
        local inv = player:getInventory()
        if not hasScrewdriver(inv) then problem(player, "Problem_NeedScrewdriver") return end
        local scrap = inv:getFirstTypeRecurse("Base.ElectronicsScrap")
        local wire = inv:getFirstTypeRecurse("Base.ElectricWire")
        if not scrap or not wire then problem(player, "Problem_NeedParts") return end
        consume(scrap)
        consume(wire)
        m.cond = math.min(100, (m.cond or 100) + REPAIR_STEP)
        pcall(addXp, player, Perks.Electricity, 4)
        reply(player, "info", { k = K .. "Repaired", a1 = math.floor(m.cond) .. "%" })

    elseif command == "admin_list" or command == "admin_wipe" or command == "admin_remove"
        or command == "admin_purge" or command == "admin_sweep" then
        if not isStaff(player) then problem(player, "Problem_AdminOnly") return end
        local m = (command == "admin_wipe" or command == "admin_remove") and adminTower(args.id) or nil
        if command == "admin_wipe" and m then
            mail()[ensureId(m)] = nil
            recount(m)
        elseif command == "admin_remove" and m then
            Core.removeTower(m)
        elseif command == "admin_purge" then
            -- every tower nobody named: leftovers of old test builds, or moved towers never renamed
            local doomed = {}
            for _, t in pairs(Core.masts()) do
                if t.name == nil or t.name == "" or string.sub(t.name, 1, 7) == "Unnamed" then doomed[#doomed + 1] = t end
            end
            for _, t in ipairs(doomed) do Core.removeTower(t) end
            reply(player, "info", { k = K .. "AdminPurged", a1 = #doomed })
        elseif command == "admin_sweep" then
            reply(player, "info", { k = K .. "AdminSweepDone", a1 = Core.sweepStray(player, 40) })
        end
        adminList(player)
    end
end

Events.OnClientCommand.Add(onClientCommand)

-- queued messages are delivered once their destination tower is powered
Events.EveryOneMinute.Add(function()
    for _, m in pairs(Core.masts()) do
        if not m.gone and m.on == true then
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

-- a tower that is gone for good takes its messages with it
function RadioMast.onMastRemoved(m)
    if m.id then mail()[m.id] = nil end
end
