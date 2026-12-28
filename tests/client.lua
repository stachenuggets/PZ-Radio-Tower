-- A multiplayer client also loads the server folder. It has no tower records, so it
-- must leave the sprites the server chose alone.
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
function isClient() return true end
function isServer() return false end
function getNumActivePlayers() return 0 end
towers["0,0,0"]=nil
require "RadioMast_Server"
require "RadioMast_Stations"
local rm=RadioMast
local squares={}
local function sprite(n) return {getName=function() return n end} end
local function object(n)
    local o={name=n}
    function o:getSprite() return sprite(self.name) end
    function o:setSpriteFromName(s) self.name=s end
    function o:transmitUpdatedSpriteToClients() end
    function o:transmitCompleteItemToClients() end
    return o
end
local function square(x,y,z)
    local k=x..","..y..","..z
    if squares[k] then return squares[k] end
    local list={}
    local s={list=list,getX=function() return x end,getY=function() return y end,getZ=function() return z end,
        getRoom=function() end,getFloor=function() end,haveElectricity=function() return true end,
        AddTileObject=function(_,o) list[#list+1]=o end,
        getObjects=function() return {size=function() return #list end,get=function(_,i) return list[i+1] end} end}
    squares[k]=s
    return s
end
IsoObject={new=function(_,_,n) return object(n) end}
function getCell() return {getGridSquare=function(_,x,y,z) return square(x,y,z) end,
    createNewGridSquare=function(_,x,y,z) return square(x,y,z) end} end
local cabinet=object(rm.MAST_SPRITE)
function cabinet:getSquare() return square(0,0,0) end
function cabinet:getDeviceData() return nil end
table.insert(square(0,0,0).list,cabinet)
local painted={}
for _,p in ipairs(rm.PIECES) do
    local o=object(rm.pieceSprite(p[4],"military",100))
    table.insert(square(p[1],p[2],p[3]).list,o)
    painted[#painted+1]={o=o,name=o.name}
end
towers["0,0,0"]={x=0,y=0,z=0,cond=100,pad={}}
rm.Core.refresh()
for _,p in ipairs(painted) do assert(p.o.name==p.name,"client repainted "..p.name.." as "..p.o.name) end
assert(cabinet.name==rm.MAST_SPRITE,"client changed the cabinet")
print("PASS: a client leaves the server's tower sprites alone")
