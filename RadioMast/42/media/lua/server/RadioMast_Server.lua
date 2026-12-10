require "RadioMast_Config"

local MODDATA = "RadioMastList"

local function masts()
    return ModData.getOrCreate(MODDATA)
end

local function key(x, y, z) return x .. "," .. y .. "," .. z end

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

-- red screen and lamp while mail waits unread (a second sprite of the mast square)
local function setAlert(obj, on)
    local want = on and RadioMast.MAST_SPRITE_ALERT or RadioMast.MAST_SPRITE
    local spr = obj:getSprite()
    if spr and spr:getName() ~= want then
        obj:setSpriteFromName(want)
        obj:transmitUpdatedSpriteToClients()
    end
end

-- ---------- the rest of the structure ----------
-- The mast is a 4x4-square structure three storeys tall (slab, legs, tower). The radio
-- cabinet is the mast object itself; every other square/storey holds a plain object with its
-- own piece of the sprite (the game limits a sprite to one square and one storey).

local PIECE_SET = {}
for _, p in ipairs(RadioMast.PIECES) do PIECE_SET[p[4]] = true end

local function hasSprite(sq, name)
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do
        local spr = objs:get(i):getSprite()
        if spr and spr:getName() == name then return true end
    end
    return false
end

local function ensurePieces(m)
    for _, p in ipairs(RadioMast.PIECES) do
        local x, y, z = m.x + p[1], m.y + p[2], m.z + p[3]
        local sq = getCell():getGridSquare(x, y, z)
        if not sq and p[3] > 0 then sq = getCell():createNewGridSquare(x, y, z, true) end
        if sq and p[3] > 0 and not sq:getRoom() then
            -- a square made in mid-air must not keep a floor tile: it would hang inside the tower
            local floor = sq:getFloor()
            if floor then
                sq:transmitRemoveItemFromSquare(floor)
                sq:RemoveTileObject(floor)
            end
        end
        if sq and not hasSprite(sq, p[4]) then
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
                if spr and spr:getName() == p[4] then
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

-- is the whole footprint loaded, outdoors and free of buildings?
local function footprintClear(x, y, z)
    for dx = RadioMast.FOOTPRINT_FROM, RadioMast.FOOTPRINT_TO do
        for dy = RadioMast.FOOTPRINT_FROM, RadioMast.FOOTPRINT_TO do
            local sq = getCell():getGridSquare(x + dx, y + dy, z)
            if not sq or not sq:isOutside() or sq:getRoom() then return false end
        end
    end
    return true
end

local function register(o)
    local sq = o:getSquare()
    if sq and isMastObject(o) then
        local k = key(sq:getX(), sq:getY(), sq:getZ())
        if not masts()[k] then
            masts()[k] = { x = sq:getX(), y = sq:getY(), z = sq:getZ(),
                           name = "Unnamed mast" }
        end
        return masts()[k]
    end
end

-- masts also appear when one is moved (picked up and placed again) or its square loads
Events.OnObjectAdded.Add(register)
Events.LoadGridsquare.Add(function(sq)
    local objs = sq:getObjects()
    for i = 0, objs:size() - 1 do register(objs:get(i)) end
end)

-- ---------- power ----------

-- the vanilla rule: until the world's power shutoff every outdoor square has mains power;
-- afterwards a square needs a generator or Live Wire
local function gridPowerOn()
    return SandboxVars.ElecShutModifier > -1
        and getGameTime():getWorldAgeHours() / 24 + (getSandboxOptions():getTimeSinceApo() - 1) * 30
            < SandboxVars.ElecShutModifier
end

local function mastPowered(obj, sq)
    if not RadioMast.REQUIRE_POWER then return true end
    if gridPowerOn() or sq:haveElectricity() then return true end
    if LiveWire and LiveWire.API and LiveWire.API.consumerPowered then
        return LiveWire.API.consumerPowered(obj) == true
    end
    return false
end

-- masts that are loaded and powered right now: { {x=,y=,z=}, ... }
local active = {}

-- ---------- boosting ----------

local function boost(dd, md)
    if not dd then return end
    if md.RM_base == nil then md.RM_base = dd:getTransmitRange() end
    if dd:getTransmitRange() < RadioMast.BOOST_RANGE then
        dd:setTransmitRange(RadioMast.BOOST_RANGE)
        if dd.transmitDeviceDataState then pcall(dd.transmitDeviceDataState, dd) end
    end
end

local function restore(dd, md)
    if not dd or md.RM_base == nil then return end
    dd:setTransmitRange(md.RM_base)
    md.RM_base = nil
    if dd.transmitDeviceDataState then pcall(dd.transmitDeviceDataState, dd) end
end

local function nearAnyMast(x, y, z)
    local r2 = RadioMast.RADIUS * RadioMast.RADIUS
    for _, m in ipairs(active) do
        local dx, dy = x - m.x, y - m.y
        if dx * dx + dy * dy <= r2 then return true end
    end
    return false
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

local function processPlayers()
    local list = isServer() and getOnlinePlayers() or nil
    local players = {}
    if list then
        for i = 0, list:size() - 1 do players[#players + 1] = list:get(i) end
    else
        for i = 0, getNumActivePlayers() - 1 do
            local p = getSpecificPlayer(i)
            if p then players[#players + 1] = p end
        end
    end
    for _, p in ipairs(players) do
        processContainer(p:getInventory(), nearAnyMast(p:getX(), p:getY(), p:getZ()))
    end
end

local function processWorldRadios(m, powered)
    local cell = getCell()
    local R = RadioMast.RADIUS
    for x = m.x - R, m.x + R do
        for y = m.y - R, m.y + R do
            for z = 0, 3 do
                local sq = cell:getGridSquare(x, y, z)
                if sq then
                    local objs = sq:getObjects()
                    for i = 0, objs:size() - 1 do
                        local o = objs:get(i)
                        if instanceof(o, "IsoWaveSignal") then
                            local dd = o:getDeviceData()
                            if dd and dd:getIsTwoWay() then
                                if powered then boost(dd, o:getModData()) else restore(dd, o:getModData()) end
                            end
                        end
                    end
                end
            end
        end
    end
end

local function tick()
    local list = masts()
    active = {}
    for k, m in pairs(list) do
        local sq = getCell():getGridSquare(m.x, m.y, m.z)
        if sq then
            local obj = findMast(sq)
            if not obj then
                removePad(m)
                removePieces(m)
                if RadioMast.onMastRemoved then RadioMast.onMastRemoved(m) end
                list[k] = nil -- mast was destroyed
            else
                ensurePieces(m)
                if not m.pad then buildPad(m) end
                local powered = mastPowered(obj, sq)
                m.on = powered
                setAlert(obj, powered and (m.unread or 0) > 0)
                if powered then active[#active + 1] = m end
                processWorldRadios(m, powered)
            end
        end
    end
    processPlayers()
end

Events.EveryOneMinute.Add(tick)

-- ---------- placing ----------

local function onClientCommand(module, command, player, args)
    if module ~= "RadioMast" or command ~= "place" then return end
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
    sq:AddSpecialObject(obj)
    obj:transmitCompleteItemToClients()

    kit:getContainer():Remove(kit)
    sendRemoveItemFromContainer(kit:getContainer(), kit)

    local m = register(obj)
    if m then
        buildPad(m)
        local f = Faction.getPlayerFaction(player)
        m.name = name
        m.owner = player:getUsername()
        m.faction = f and f:getName() or nil
        m.on = mastPowered(obj, sq)
        ensurePieces(m)
    end
end

Events.OnClientCommand.Add(onClientCommand)

-- shared with the messaging code
RadioMast.Core = { masts = masts, key = key, findMast = findMast, mastPowered = mastPowered, setAlert = setAlert }
