-- Exercise the client lighting callback without an active world or server.
local lua = "RadioMast/42/media/lua/"
package.path = lua .. "shared/?.lua;" .. lua .. "client/?.lua;" .. package.path
local tick
Events = {
    OnObjectAdded = {Add=function() end},
    LoadGridsquare = {Add=function() end},
    OnTick = {Add=function(f) tick=f end}
}
require "RadioMast_Beacon"

local ms, hour, changes = 0, 18, 0
function getTimestampMs() return ms end
function getGameTime() return {getTimeOfDay=function() return hour end} end
local squares = {}
local function key(x,y,z) return x..","..y..","..z end
function getCell()
    return {getGridSquare=function(_,x,y,z) return squares[key(x,y,z)] end}
end

local function place(x,y,z,name)
    local obj = {name=name}
    function obj:getSprite() return self end
    function obj:getName() return self.name end
    function obj:setSpriteFromName(n)
        assert(n ~= self.name, "unnecessary sprite update")
        changes = changes + 1
        self.name = n
    end
    local square = {
        getX=function() return x end, getY=function() return y end, getZ=function() return z end,
        getObjects=function() return {size=function() return 1 end, get=function() return obj end} end
    }
    squares[key(x,y,z)] = square
    return obj, square
end

local cabinet, anchor = place(0,0,0,RadioMast.MAST_SPRITE)
local tips = {}
for _,p in ipairs(RadioMast.PIECES) do
    if RadioMast.BEACON_LIT[p[4]] then
        tips[p[4]] = place(p[1],p[2],p[3],p[4])
    end
end
RadioMast.watchBeacon(anchor)
local function check(time,clock,lit)
    ms, hour = time, clock
    tick()
    for name,obj in pairs(tips) do
        assert(obj.name == (lit and RadioMast.BEACON_LIT[name] or name), "incorrect beacon at "..time)
    end
end
check(0,18.99,false)
check(2000,19,true)
check(2300,19,true)
assert(changes==4, "one update per tip and phase")
check(2650,19,false)
cabinet.name=RadioMast.OFF
check(4000,23,false)
cabinet.name=RadioMast.WORN_ALERT
check(4200,23,true)
cabinet.name=RadioMast.BROKEN
check(4400,23,false)
cabinet.name=RadioMast.MAST_SPRITE_ALERT
check(6000,5.99,true)
check(6200,6,false)
squares["0,0,0"]=nil
check(8000,21,false)
print("PASS: beacon phases, power, broken and unread cabinets, sunrise and unloading")
