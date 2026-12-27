-- Animation is local. Clients never send a sprite update for a flash.
require "RadioMast_Config"
local sites={}
local cabinet={}
for _,n in ipairs(RadioMast.SPRITE_LIST) do cabinet[n]=true end
local function watch(sq)
    local x,y,z=sq:getX(),sq:getY(),sq:getZ()
    sites[x..","..y..","..z]={x=x,y=y,z=z}
end
RadioMast.watchBeacon=watch

local function inspect(o,sq)
    local spr=o:getSprite()
    if sq and spr and cabinet[spr:getName()] then watch(sq) end
end
Events.OnObjectAdded.Add(function(o) inspect(o,o:getSquare()) end)
Events.LoadGridsquare.Add(function(sq)
    local list=sq:getObjects()
    for i=0,list:size()-1 do inspect(list:get(i),sq) end
end)

local function findCabinet(sq)
    if not sq then return nil end
    local list=sq:getObjects()
    for i=0,list:size()-1 do
        local spr=list:get(i):getSprite()
        if spr and cabinet[spr:getName()] then return spr:getName() end
    end
end

local function phase(site,on)
    local complete=true
    for _,p in ipairs(RadioMast.PIECES) do
        local lit=RadioMast.BEACON_LIT[p[4]]
        if lit then
            local sq=getCell():getGridSquare(site.x+p[1],site.y+p[2],site.z+p[3])
            local found=false
            if sq then
                local list=sq:getObjects()
                for i=0,list:size()-1 do
                    local o=list:get(i)
                    local spr=o:getSprite()
                    local n=spr and spr:getName()
                    if n==lit or n==p[4] then
                        local target=on and lit or p[4]
                        if n~=target then o:setSpriteFromName(target) end
                        found=true
                        break
                    end
                end
            end
            if not found then complete=false end
        end
    end
    if complete then site.lit=on end
end

local nextCheck=0
local function update()
    local ms=getTimestampMs()
    if ms<nextCheck then return end
    nextCheck=ms+100
    local hour=getGameTime():getTimeOfDay()
    local blink=(hour>=19 or hour<6) and (ms%2000)<650
    for k,site in pairs(sites) do
        local n=findCabinet(getCell():getGridSquare(site.x,site.y,site.z))
        if not n then sites[k]=nil
        else
            local on=blink and n~=RadioMast.OFF and n~=RadioMast.BROKEN
            if site.lit~=on then phase(site,on) end
        end
    end
end
Events.OnTick.Add(update)
