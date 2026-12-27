require "RadioMast_Config"
require "RadioMast_Site"

local MODDATA = "RadioMastList"
local LIMBO_HOURS = 72        -- a tower that vanished is remembered this long (moving it keeps its mail)

local function masts()
    return ModData.getOrCreate(MODDATA)
end

local function key(x, y, z) return x .. "," .. y .. "," .. z end

local function now()
    return getGameTime():getWorldAgeHours()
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

local function factionNameOf(player)
    local f = Faction.getPlayerFaction(player)
    return f and f:getName() or nil
end

local SPRITE_SET = {}
for _, n in ipairs(RadioMast.SPRITE_LIST) do SPRITE_SET[n] = true end

local function isMastObject(o)
    local spr = o and o:getSprite()
    return spr ~= nil and SPRITE_SET[spr:getName()] == true
end

local function findMast(sq)
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local o = objs:get(i)
        if isMastObject(o) then return o end
    end
end

-- Power and mechanical failure take precedence over mail.
local function setAlert(obj, on)
    local sq = obj:getSquare()
    if not sq then return end
    local m = masts()[key(sq:getX(),sq:getY(),sq:getZ())]
    local condition = m and m.cond or 100
    local want = on and RadioMast.MAST_SPRITE_ALERT or RadioMast.MAST_SPRITE
    if condition <= 0 then want = RadioMast.BROKEN
    elseif m and m.on == false then want = RadioMast.OFF
    elseif condition < 25 then want = on and RadioMast.WORN_ALERT or RadioMast.WORN end
    local spr = obj:getSprite()
    if spr and spr:getName() ~= want then
        obj:setSpriteFromName(want)
        obj:transmitUpdatedSpriteToClients()
    end
end

-- ---------- the rest of the structure ----------
-- The mast is a 4x4-square structure four storeys tall (pad, legs, tower). The radio
-- cabinet is the mast object itself; every other square/storey holds a plain object with its
-- own piece of the sprite (the game limits a sprite to one square and one storey).

local function hasSprite(sq, name)
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local spr = objs:get(i):getSprite()
        if spr and (spr:getName() == name or spr:getName() == RadioMast.BEACON_LIT[name]) then return true end
    end
    return false
end

local function ensurePieces(m)
    for _, p in ipairs(RadioMast.PIECES) do
        local x, y, z = m.x + p[1], m.y + p[2], m.z + p[3]
        local sq = getCell():getGridSquare(x, y, z)
        local created = not sq and p[3] > 0
        if created then sq = getCell():createNewGridSquare(x,y,z,true) end
        if created and sq and not sq:getRoom() then
            -- a square made in mid-air must not keep a floor tile: it would hang inside the tower
            local floor = sq:getFloor()
            if floor then
                sq:transmitRemoveItemFromSquare(floor)
                sq:RemoveTileObject(floor)
            end
        end
        if sq and (p[3] == 0 or (not sq:getRoom() and not sq:getFloor())) and not hasSprite(sq, p[4]) then
            local obj = IsoObject.new(getCell(), sq, p[4])
            sq:AddTileObject(obj)
            obj:transmitCompleteItemToClients()
        end
    end
end

local function removePieces(m)
    for _, p in ipairs(RadioMast.PIECES) do
        local sq = getCell():getGridSquare(m.x + p[1], m.y + p[2], m.z + p[3])
        if sq then
            local objs = sq:getObjects()
            for i = objs:size() - 1, 0, -1 do
                local o = objs:get(i)
                local spr = o:getSprite()
                if spr and (spr:getName() == p[4] or spr:getName()==RadioMast.BEACON_LIT[p[4]]) then
                    sq:transmitRemoveItemFromSquare(o)
                    sq:RemoveTileObject(o)
                end
            end
        end
    end
end

-- ---------- concrete pad ----------
-- The pad is real floor (floors draw before everything, so they can't paint over a character
-- the way an object sprite would). Each floor it replaces is remembered in the mast's saved
-- entry and put back when the mast goes.

local function setFloor(sq, name)
    sq:addFloor(name)
    sq:RecalcAllWithNeighbours(true)
    local f = sq:getFloor()
    if f then f:transmitCompleteItemToClients() end
end

local function buildPad(m)
    m.pad = m.pad or {}
    for dx = RadioMast.FOOTPRINT_FROM, RadioMast.FOOTPRINT_TO do
        for dy = RadioMast.FOOTPRINT_FROM, RadioMast.FOOTPRINT_TO do
            local x, y = m.x + dx, m.y + dy
            local sq = getCell():getGridSquare(x, y, m.z)
            local floor = sq and sq:getFloor()
            local spr = floor and floor:getSprite()
            if spr and not sq:getRoom() and spr:getName() ~= RadioMast.PAD_SPRITE then
                m.pad[#m.pad + 1] = { x = x, y = y, o = spr:getName() }
                setFloor(sq, RadioMast.PAD_SPRITE)
            end
        end
    end
end

local function removePad(m)
    for _, p in ipairs(m.pad or {}) do
        local sq = getCell():getGridSquare(p.x, p.y, m.z)
        local floor = sq and sq:getFloor()
        local spr = floor and floor:getSprite()
        if spr and spr:getName() == RadioMast.PAD_SPRITE then setFloor(sq, p.o) end
    end
    m.pad = nil
end

local footprintClear=RadioMast.checkSite

-- ---------- registry ----------

-- a tower whose object is gone from a loaded square (picked up, or destroyed)
local function vanished(m)
    if m.gone then return true end
    local sq = getCell():getGridSquare(m.x, m.y, m.z)
    return sq ~= nil and findMast(sq) == nil
end

-- Moving a tower (pick it up, place it again) gives the game a fresh object, so the old entry
-- is adopted by the new one: same name, mail and condition. The placer is the closest player;
-- the entry must belong to that player or their faction.
local function adopt(newEntry, o)
    local sq = o:getSquare()
    local placer, best
    for _, p in ipairs(onlinePlayers()) do
        local d = IsoUtils.DistanceTo(p:getX(), p:getY(), sq:getX() + 0.5, sq:getY() + 0.5)
        if d <= 8 and (not best or d < best) then placer, best = p, d end
    end
    if not placer then return nil end
    local fac = factionNameOf(placer)
    local pick, pickKey, pickAge
    for k, m in pairs(masts()) do
        if m ~= newEntry and vanished(m) then
            local mine = (m.faction and m.faction == fac) or (not m.faction and m.owner == placer:getUsername())
            if mine then
                local age = m.gone and (now() - m.gone) or 0
                if not pickAge or age < pickAge then pick, pickKey, pickAge = m, k, age end
            end
        end
    end
    return pick, pickKey
end

-- Index placed radios by their loaded square. Re-read the actual object list
-- before boosting, so unloading a chunk never retains Java objects.
local receivers={}
local function indexRadio(o,sq)
    if sq and instanceof(o,"IsoWaveSignal") then
        local x,y,z=sq:getX(),sq:getY(),sq:getZ()
        receivers[key(x,y,z)]={x=x,y=y,z=z}
    end
end

local function register(o, noAdopt)
    local sq = o:getSquare()
    indexRadio(o,sq)
    if not (sq and isMastObject(o)) then return nil end
    local k = key(sq:getX(), sq:getY(), sq:getZ())
    local m = masts()[k]
    if m then
        m.gone = nil
        return m
    end
    m = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), name = "Unnamed tower", cond = 100 }
    if not noAdopt then
        local old, oldKey = adopt(m, o)
        if old then
            removePad(old)
            removePieces(old)
            masts()[oldKey] = nil
            old.x, old.y, old.z, old.gone, old.pad = m.x, m.y, m.z, nil, nil
            m = old
        end
    end
    masts()[k] = m
    return m
end

-- towers also appear when one is moved or when their square loads. While one is being built
-- from a kit (`building`) the event must not mistake it for a moved tower.
local building = false
Events.OnObjectAdded.Add(function(o) register(o, building) end)
Events.LoadGridsquare.Add(function(sq)
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do register(objs:get(i), true) end
end)

-- ---------- power ----------

-- the vanilla rule: until the world's power shutoff every outdoor square has mains power;
-- afterwards a square needs a generator or Live Wire
local function gridPowerOn()
    return SandboxVars.ElecShutModifier > -1
        and getGameTime():getWorldAgeHours() / 24 + (getSandboxOptions():getTimeSinceApo() - 1) * 30
            < SandboxVars.ElecShutModifier
end

-- returns powered, reason ("broken" when worn out)
local function mastPowered(obj, sq, m)
    if m and (m.cond or 100) <= 0 then return false, "broken" end
    if not RadioMast.opt("RequirePower") then return true end
    if gridPowerOn() or sq:haveElectricity() then return true end
    if LiveWire and LiveWire.API and LiveWire.API.consumerPowered then
        return LiveWire.API.consumerPowered(obj) == true
    end
    return false
end

-- towers that are loaded and powered right now
local active = {}

local function nearTower(x, y)
    local r2 = RadioMast.opt("Radius") ^ 2
    for _, m in ipairs(active) do
        local dx, dy = x - m.x - 0.5, y - m.y - 0.5
        if m.on and dx * dx + dy * dy <= r2 then return true end
    end
    return false
end

-- ---------- boosting ----------

local function boost(dd, md)
    if not dd then return end
    local range = RadioMast.opt("BoostRange")
    if md.RM_base == nil then md.RM_base = dd:getTransmitRange() end
    range=math.max(range,md.RM_base)
    if dd:getTransmitRange() ~= range then
        dd:setTransmitRange(range)
        if dd.transmitDeviceDataState then pcall(dd.transmitDeviceDataState, dd) end
    end
end

local function restore(dd, md)
    if not dd or md.RM_base == nil then return end
    dd:setTransmitRange(md.RM_base)
    md.RM_base = nil
    if dd.transmitDeviceDataState then pcall(dd.transmitDeviceDataState, dd) end
end

local function processContainer(inv, near)
    local items = inv:getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local dd = it.getDeviceData and it:getDeviceData()
        if dd and dd:getTransmitRange() ~= nil and (dd:getIsTwoWay()) then
            local md = it:getModData()
            if near then boost(dd, md) else restore(dd, md) end
        end
        if instanceof(it, "InventoryContainer") then
            processContainer(it:getInventory(), near)
        end
    end
end

local function processWorldRadios()
    local cell = getCell()
    for id,loc in pairs(receivers) do
        local sq=cell:getGridSquare(loc.x,loc.y,loc.z)
        local found=false
        if sq then
            local near=nearTower(loc.x+.5,loc.y+.5)
            local objects=sq:getObjects()
            for i=0,objects:size()-1 do
                local o=objects:get(i)
                if instanceof(o,"IsoWaveSignal") then
                    found=true
                    local dd=o:getDeviceData()
                    if dd and dd:getIsTwoWay() then
                        if near then boost(dd,o:getModData()) else restore(dd,o:getModData()) end
                    end
                end
            end
        end
        if not found then receivers[id]=nil end
    end
end

-- ---------- the minute tick ----------

local function tick()
    local list = masts()
    active = {}
    local t = now()
    local wearDays = RadioMast.opt("WearDays")
    local noise = RadioMast.opt("AttractRadius")
    for k, m in pairs(list) do
        local sq = getCell():getGridSquare(m.x, m.y, m.z)
        if sq then
            local obj = findMast(sq)
            if not obj then
                if not m.gone then
                    -- picked up or destroyed: tidy the structure, keep the entry for a while so
                    -- a moved tower can claim its name, mail and condition
                    m.gone = t
                    m.on, m.unread = false, 0
                    removePad(m)
                    removePieces(m)
                end
            else
                m.gone = nil
                ensurePieces(m)
                if not m.pad then buildPad(m) end
                local powered = mastPowered(obj, sq, m)
                if powered and wearDays > 0 then
                    m.cond = math.max(0, (m.cond or 100) - 100 / (wearDays * 24 * 60))
                    powered = m.cond > 0
                end
                m.on = powered
                if powered then
                    active[#active + 1] = m
                    if noise > 0 then
                        addSound(obj, m.x, m.y, m.z, noise, noise)
                    end
                end
                setAlert(obj, powered and (m.unread or 0) > 0)
            end
        else
            -- Queue mail while unloaded. Keep the tower registered for its next load.
            m.on = false
        end
        if m.gone and t - m.gone > LIMBO_HOURS then
            if RadioMast.onMastRemoved then RadioMast.onMastRemoved(m) end
            list[k] = nil
        end
    end
    processWorldRadios()
    for _, p in ipairs(onlinePlayers()) do
        processContainer(p:getInventory(), nearTower(p:getX(), p:getY()))
    end
end

Events.EveryOneMinute.Add(tick)

-- ---------- placing ----------

local function onClientCommand(module, command, player, args)
    if module ~= "RadioMast" or command ~= "place" then return end
    if not args or type(args.x)~="number" or type(args.y)~="number" or type(args.z)~="number"
        or args.x%1~=0 or args.y%1~=0 or args.z~=math.floor(player:getZ()) then return end
    local sq = getCell():getGridSquare(args.x, args.y, args.z)
    if not sq or not sq:isFree(false) or not footprintClear(args.x, args.y, args.z) then return end
    if IsoUtils.DistanceTo(player:getX(), player:getY(), args.x + 0.5, args.y + 0.5) > 4 then return end

    local inv = player:getInventory()
    local kit = inv:getFirstTypeRecurse("RadioMast.RadioMastKit")
    if not kit then return end
    local name = type(args.name) == "string" and args.name:gsub("^%s+", ""):gsub("%s+$", "") or ""
    name = string.sub(name, 1, 24)
    if name == "" then return end

    -- the mast is a real radio object so the cabinet opens the vanilla radio window;
    -- its built-in radio comes from the RadioMastUnit item definition
    local unit = instanceItem("RadioMast.RadioMastUnit")
    local deviceData = unit and unit:getDeviceData()
    if not deviceData then return end

    local obj = IsoRadio.new(getCell(), sq, getSprite(RadioMast.MAST_SPRITE))
    obj:setDeviceData(deviceData)
    building = true
    sq:AddSpecialObject(obj)
    building = false
    obj:transmitCompleteItemToClients()

    local container = kit:getContainer()
    container:Remove(kit)
    sendRemoveItemFromContainer(container, kit)

    local m = register(obj, true)          -- a new tower: never adopts an old entry
    if m then
        m.name = name
        m.owner = player:getUsername()
        m.faction = factionNameOf(player)
        m.cond = 100
        m.on = (mastPowered(obj, sq, m))
        buildPad(m)
        ensurePieces(m)
        setAlert(obj,false)
        if RadioMast.watchBeacon then RadioMast.watchBeacon(sq) end
    end
end

Events.OnClientCommand.Add(onClientCommand)

-- remove a tower and everything of it (admin tools)
local function removeTower(m)
    m.on = false
    local sq = getCell():getGridSquare(m.x, m.y, m.z)
    local obj = sq and findMast(sq)
    removePad(m)
    removePieces(m)
    if obj then
        sq:transmitRemoveItemFromSquare(obj)
        sq:RemoveTileObject(obj)
    end
    if RadioMast.onMastRemoved then RadioMast.onMastRemoved(m) end
    masts()[key(m.x, m.y, m.z)] = nil
end

-- Remove tower pieces that no live tower owns: leftovers of towers from older versions of the
-- mod, or of towers that were destroyed while their squares were not loaded. Looks only at the
-- loaded squares around the player. A piece is any object whose sprite is one of this mod's.
local function sweepStray(player, radius)
    local keep = {}
    for _, m in pairs(masts()) do
        if not m.gone then
            for _, spr in ipairs(RadioMast.SPRITE_LIST) do keep[key(m.x, m.y, m.z) .. spr] = true end
            for _,p in ipairs(RadioMast.PIECES) do
                local pos=key(m.x+p[1],m.y+p[2],m.z+p[3])
                keep[pos..p[4]]=true
                if RadioMast.BEACON_LIT[p[4]] then keep[pos..RadioMast.BEACON_LIT[p[4]]]=true end
            end
        end
    end
    local px, py = math.floor(player:getX()), math.floor(player:getY())
    local removed = 0
    for x = px - radius, px + radius do
        for y = py - radius, py + radius do
            for z = 0, 6 do
                local sq = getCell():getGridSquare(x, y, z)
                if sq then
                    local objs = sq:getObjects()
                    for i = objs:size() - 1, 0, -1 do
                        local o = objs:get(i)
                        local spr = o:getSprite()
                        local name = spr and spr:getName()
                        if name and string.match(name, "^radiomast_01_%d+$") and name ~= RadioMast.PAD_SPRITE
                           and not keep[key(x, y, z) .. name] then
                            sq:transmitRemoveItemFromSquare(o)
                            sq:RemoveTileObject(o)
                            removed = removed + 1
                        end
                    end
                end
            end
        end
    end
    return removed
end

-- shared with the messaging code
RadioMast.Core = {
    masts = masts, key = key, now = now, findMast = findMast, mastPowered = mastPowered,
    refresh = tick, setAlert = setAlert, onlinePlayers = onlinePlayers, nearTower = nearTower,
    factionNameOf = factionNameOf, removeTower = removeTower, sweepStray = sweepStray,
}
