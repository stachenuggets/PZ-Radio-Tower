-- Run from the repository root with lua tests/coverage.lua (Lua 5.1 or newer).
-- Exercise the real server callbacks with just the world/radio API stubbed.
function isClient() return false end
local lua = "RadioMast/42/media/lua/"
package.path = lua .. "shared/?.lua;" .. lua .. "server/?.lua;" .. package.path
local function event()
    local e = {}
    e.Add = function(f) e.fire = f end
    return e
end
Events = { OnObjectAdded=event(), LoadGridsquare=event(), EveryOneMinute=event(), OnClientCommand=event() }
local options = { WearDays=0, AttractRadius=0, RequirePower=true, Radius=15, BoostRange=30000 }
SandboxVars = { RadioMast=options, ElecShutModifier=-1 }
local towers, grid, reads = {}, {}, 0
ModData = { getOrCreate=function(id) assert(id=="RadioMastList") return towers end }
function getGameTime() return {getWorldAgeHours=function() return 12 end} end
function getSandboxOptions() return {getTimeSinceApo=function() return 1 end} end
function isServer() return true end
function instanceof(o, kind) return o.kind==kind end
local function list(items)
    items.size = function(self) return #self end
    items.get = function(self, i) return self[i+1] end
    return items
end
local players = list({})
function getOnlinePlayers() return players end
local cell = {}
function getCell() return cell end
function cell:getGridSquare(x,y,z)
    reads = reads + 1
    return grid[RadioMast.Core.key(x,y,z)]
end
require "RadioMast_Server"
local core = RadioMast.Core
-- Omit the decorative pieces to isolate coverage grid lookups.
RadioMast.PIECES = {}
local function square(x,y,z)
    local s = {objects=list({}), powered=false, id=core.key(x,y,z)}
    function s:getX() return x end
    function s:getY() return y end
    function s:getZ() return z end
    function s:getObjects() return self.objects end
    function s:haveElectricity() return self.powered end
    function s:transmitRemoveItemFromSquare() end
    function s:RemoveTileObject(o)
        for i,obj in ipairs(self.objects) do
            if obj==o then table.remove(self.objects,i) return end
        end
    end
    grid[s.id]=s
    return s
end
local function radio(s,base,name)
    local r = {range=base, writes=0, md={}, name=name or "receiver", twoWay=true}
    if s then r.kind="IsoWaveSignal"; table.insert(s.objects,r) end
    function r:getSquare() return s end
    function r:getSprite() return self end
    function r:getName() return self.name end
    function r:setSpriteFromName(n) self.name=n end
    function r:transmitUpdatedSpriteToClients() end
    function r:getModData() return self.md end
    function r:getDeviceData() return self end
    function r:getIsTwoWay() return self.twoWay end
    function r:getTransmitRange() return self.range end
    function r:setTransmitRange(v) self.range=v; self.writes=self.writes+1 end
    function r:transmitDeviceDataState() end
    return r
end
local function tower(x)
    local s=square(x,0,0)
    radio(s,7500,RadioMast.MAST_SPRITE)
    Events.LoadGridsquare.fire(s)
    towers[s.id].pad={}
    return s, towers[s.id]
end
local function tick()
    reads=0
    Events.EveryOneMinute.fire()
    return reads
end
local left, a = tower(0)
local right, b = tower(20)
local overlap=square(10,0,5)
local portable=radio(nil,2000)
local bag={kind="InventoryContainer",getInventory=function()
    return {getItems=function() return list({portable}) end}
end}
players[1]={getX=function() return 10.5 end, getY=function() return .5 end,
    getInventory=function() return {getItems=function() return list({bag}) end} end}
local placed=radio(overlap,7500)
local listenOnly=radio(overlap,100)
listenOnly.twoWay=false
local strong=radio(overlap,45000)
Events.LoadGridsquare.fire(overlap)
Events.LoadGridsquare.fire(overlap)
local edge=radio(square(0,15,-1),6000)
local corner=radio(square(15,15,0),6100)
Events.OnObjectAdded.fire(edge)
Events.OnObjectAdded.fire(corner)
left.powered=true
local baseReads=tick()
assert(baseReads<=8,"coverage should visit indexed squares only")
assert(placed.range==30000 and portable.range==30000,"placed and carried coverage must agree")
assert(edge.range==30000 and corner.range==6100,"use a circle on all storeys")
assert(listenOnly.writes==0 and strong.range==45000,"respect receiver type and native range")
left.powered=false
right.powered=true
tick()
assert(placed.writes==1 and portable.writes==1,"switching towers must not flap a shared radio")
assert(edge.range==6000 and edge.md.RM_base==nil,"restore original range outside coverage")
options.Radius=100
assert(tick()==baseReads,"changing radius must not scale square scans")
options.BoostRange=21000
tick()
assert(placed.range==21000 and portable.range==21000,"apply a reduced range without losing baseline")
right.powered=false
tick()
assert(placed.range==7500 and portable.range==2000 and not placed.md.RM_base,"power loss restores ranges")
SandboxVars.ElecShutModifier=1
tick()
assert(a.on and b.on and placed.range==21000,"mains power covers both towers before shutoff")
SandboxVars.ElecShutModifier=-1
LiveWire={API={consumerPowered=function(o) return o:getSquare()==right end}}
tick()
assert(not a.on and b.on and placed.range==21000,"Live Wire can maintain one tower after shutoff")
LiveWire=nil
tick()
assert(not a.on and not b.on and placed.range==7500,"losing Live Wire restores ranges")
grid[overlap.id]=nil
left.powered=true
tick()
assert(tick()==baseReads-1 and placed.range==7500,"unloaded squares leave the index")
grid[overlap.id]=overlap
Events.LoadGridsquare.fire(overlap)
tick()
assert(placed.range==21000,"reloading a square reindexes its radios")
corner:getSquare():RemoveTileObject(corner)
tick()
assert(tick()==baseReads-1,"empty squares leave the index")
grid[left.id]=nil
tick()
assert(not core.nearTower(10.5,.5) and placed.range==7500 and portable.range==2000,
    "unloading the only live tower must clear coverage")
assert(not a.on and not a.gone,"unloaded towers should be offline but keep their registration")
grid[left.id]=left
Events.LoadGridsquare.fire(left)
tick()
assert(a.on and placed.range==21000,"a reloaded tower resumes coverage")
options.WearDays=1
a.parts.transmitter=.001
tick()
assert(a.cond==0 and not a.on and placed.range==7500,"broken tower must stop relaying on the wear tick")
right.powered=true
tick()
assert(core.nearTower(10.5,.5))
core.removeTower(b)
assert(not core.nearTower(10.5,.5),"removed tower must stop relaying immediately")
tick()
assert(placed.range==7500 and portable.range==2000,"removing last tower restores both receivers")
print("PASS: overlap, distance, nested inventory, range changes, cache pruning, wear and removal")
