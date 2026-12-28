-- Real registry callbacks, with a legacy save at a recently vacated square.
function isClient() return false end
local lua="RadioMast/42/media/lua/"
package.path=lua.."shared/?.lua;"..lua.."server/?.lua;"..package.path
local t=34
local function event()
    local e={}
    e.Add=function(fn) e.call=fn end
    return e
end
Events={OnClientCommand=event(),OnObjectAdded=event(),LoadGridsquare=event(),EveryOneMinute=event()}
local old={id="old",name="North",owner="Lin",x=0,y=0,z=0,cond=39,gone=30,seq=3}
local towers={["0,0,0"]=old}
local mail={old={{id=5,d=20,text="Keep me",read=true},{id=6,text="Wait for power"}}}
local save={RadioMastList=towers,RadioMastMail=mail,RadioMastNetwork={}}
ModData={getOrCreate=function(k) return save[k] end}
SandboxVars={RadioMast={RequirePower=false,WearDays=0,AttractRadius=0}}
Faction={getPlayerFaction=function() end}
IsoUtils={DistanceTo=function(x,y,a,b) return math.sqrt((x-a)^2+(y-b)^2) end}
local id=100
function ZombRand() id=id+1 return id end
function isServer() return true end
function instanceof(o,k) return false end
function getGameTime() return {getWorldAgeHours=function() return t end} end
local actors={}
function actors:size() return #self end
function actors:get(i) return self[i+1] end
function getOnlinePlayers() return actors end
require "RadioMast_Server"
require "RadioMast_Stations"
local rm=RadioMast
local core=rm.Core
local world={}
local function square(x)
    local s={getX=function() return x end,getY=function() return 0 end,getZ=function() return 0 end,
        isFree=function() return true end,getFloor=function() end}
    local objects={size=function() return s.obj and 1 or 0 end,get=function() return s.obj end}
    function s:getObjects() return objects end
    function s:AddSpecialObject(o)
        self.obj=o
        Events.OnObjectAdded.call(o)
    end
    world[x]=s
    return s
end
function getCell() return {getGridSquare=function(_,x,y,z) return y==0 and z==0 and world[x] or nil end} end
local original=square(0)
local nextSite=square(5)
local function player(name,x)
    return {getX=function() return x end,getY=function() return 0 end,getZ=function() return 0 end,
        getUsername=function() return name end}
end
local sam,lin=player("Sam",0),player("Lin",5)
local kit={}
local inv={getFirstTypeRecurse=function() return kit end,Remove=function() end}
function kit:getContainer() return inv end
function sam:getInventory() return inv end
function sendRemoveItemFromContainer() end
function instanceItem() return {getDeviceData=function() return {} end} end
function getSprite(s) return {getName=function() return s end} end
IsoRadio={new=function(_,s,sp)
    return {getSquare=function() return s end,getSprite=function() return sp end,
        setDeviceData=function() end,transmitCompleteItemToClients=function() end}
end}
-- Isolate migration from the existing terrain and cursor tests.
rm.PIECES={}
for i=-3,0 do
    local sq=world[i] or square(i)
    function sq:isOutside() return true end
    function sq:getRoom() end
    function sq:isVehicleIntersecting() return false end
    function sq:getFloor() return {getSprite=function() return getSprite("road") end} end
    function sq:HasTree() return false end
    function sq:HasStairs() return false end
    function sq:getMovingObjects() return {size=function() return 0 end} end
    function sq:addFloor() end
    function sq:RecalcAllWithNeighbours() end
end
function getCell()
    return {getGridSquare=function(_,x,y,z) if z==0 then return world[x] end end}
end
-- The floor replacement API transmits the resulting floor.
local function floor() return {getSprite=function() return getSprite("road") end,transmitCompleteItemToClients=function() end} end
for i=-3,0 do world[i].getFloor=floor end
local registry=core.masts()
assert(old.rmSchema==2 and old.parts.cabinet==39 and old.seq==6 and mail.old[1].legacyRead)
Events.OnClientCommand.call("RadioMast","place",sam,{x=0,y=0,z=0,name="South",style="survivor"})
local fresh=registry["0,0,0"]
assert(fresh.owner=="Sam" and fresh.style=="survivor" and fresh.cond==100 and fresh.id~="old")
assert(registry["held:old"]==old and old.owner=="Lin" and not mail[fresh.id])
core.refresh()
assert(old.gone==30 and not old.on)
actors[1]=lin
nextSite:AddSpecialObject(IsoRadio.new(getCell(),nextSite,getSprite(rm.MAST_SPRITE)))
assert(registry["5,0,0"]==old and not old.held and not old.gone)
assert(old.owner=="Lin" and old.id=="old" and old.cond==39)
assert(mail.old[1].text=="Keep me" and not mail.old[2].d)
assert(registry["0,0,0"]==fresh and original.obj)
print("PASS: legacy registry, new kit on vacated site, correct owner, pending mail and condition after move")
