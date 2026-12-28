-- Synthetic server load using the mod's real registry, power tick, reception,
-- delivery and receipt code. Only Project Zomboid's Java objects are simulated.
function isClient() return false end
local lua="RadioMast/42/media/lua/"
package.path=lua.."shared/?.lua;"..lua.."server/?.lua;"..package.path
local started=os.clock()
local clock,ms=12,0
function getTimestampMs() return ms end
function getGameTime() return {getWorldAgeHours=function() return clock end} end
function isServer() return true end
function instanceof(obj,kind) return obj.kind==kind end
local function event() return {Add=function(_) end} end
Events={OnObjectAdded=event(),LoadGridsquare=event(),EveryOneMinute=event(),OnClientCommand=event()}
local towers,boxes={},{}
local data={RadioMastList=towers,RadioMastMail=boxes,RadioMastNetwork={}}
ModData={getOrCreate=function(k) return assert(data[k],k) end}
SandboxVars={ElecShutModifier=-1,RadioMast={WearDays=0,AttractRadius=0}}
Faction={getPlayerFaction=function() return nil end}
local sender={getUsername=function() return "Dispatcher" end}
local empty={size=function() return 0 end}
function getOnlinePlayers() return empty end
local reads,grid,cell=0,{},{}
function getCell() return cell end
function cell:getGridSquare(x,y,z)
    reads=reads+1
    return grid[RadioMast.Core.key(x,y,z)]
end
require "RadioMast_Mail"
local rm=RadioMast
local core=rm.Core
local nodes,anchors={},{}
local changes=0
local function object(x,y,z,name)
    local obj={name=name}
    function obj:getName() return self.name end
    function obj:getSprite() return self end
    function obj:setSpriteFromName(n) self.name=n end
    function obj:transmitUpdatedSpriteToClients() changes=changes+1 end
    local objects={size=function() return 1 end,get=function() return obj end}
    local sq={getX=function() return x end,getY=function() return y end,getZ=function() return z end,
              getObjects=function() return objects end,getRoom=function() end,getFloor=function() end,
              haveElectricity=function(self) return self.powered end}
    function obj:getSquare() return sq end
    grid[core.key(x,y,z)]=sq
    return sq
end
local count,rounds=500,20
for i=1,count do
    local x,y=40*(i%25)-520,math.floor(i/25)*40
    local m={x=x,y=y,z=0,id="m"..i,callsign="KNOX-"..i,owner="Dispatcher",name="Relay "..i,
             pad={},cond=100,style=rm.styles[1+i%3]}
    towers[core.key(x,y,0)]=m
    nodes[i]=m
    anchors[i]=object(x,y,0,rm.MAST_SPRITE)
    anchors[i].powered=i%5~=0
    for _,p in ipairs(rm.PIECES) do object(x+p[1],y+p[2],p[3],p[4]) end
end
core.refresh()
assert(reads==count*(#rm.PIECES+1),"unexpected square scans")
assert(changes>0,"style swaps were skipped")
local baseline=changes
core.refresh()
assert(changes==baseline,"unchanged structures resent")
local before=reads
local samples=0
for i,m in ipairs(nodes) do
    for j=1,20 do
        local x,y=m.x+.5+j,m.y+.5
        local s=core.signalAt(x,y,false)
        assert((s>0)==(i%5~=0 and j<=15))
        assert((s>0)==core.nearTower(x,y))
        samples=samples+1
    end
end
assert(before==reads,"coverage queries must not rescan map tiles")
local queued,deliveries=0,0
for n=1,rounds do
    ms=ms+16000
    local ok,total,q=rm.Network.send(nodes[1],sender,"*","Forecast "..n)
    assert(ok and total==count-1 and q==count/5)
    queued=queued+q
    deliveries=deliveries+total
end
assert(deliveries==9980 and queued==2000)
for i=1,count do anchors[i].powered=true end
clock=clock+1/60
core.refresh()
rm.Network.tick()
rm.Network.tick()
for i=2,count do
    local box=boxes[nodes[i].id]
    assert(#box==rounds and nodes[i].unread==rounds)
    for j,msg in ipairs(box) do
        assert(msg.text=="Forecast "..j and msg.d and msg.id==j)
    end
end
for _,tx in ipairs(nodes[1].sent) do
    assert(tx.queued==0 and tx.delivered==count-1 and tx.failed==0,"receipt drift")
end
print(string.format("PASS: %d simulated towers, %d coverage samples, %d deliveries (%d initially queued), %.3f CPU seconds",
    count,samples,deliveries,queued,os.clock()-started))
