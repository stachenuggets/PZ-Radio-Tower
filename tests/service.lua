-- Exercise server service commands, using ordinary tables as inventory and world adapters.
local lua="RadioMast/42/media/lua/"
package.path=lua.."shared/?.lua;"..lua.."server/?.lua;"..package.path
local now=12
local opts={WearDays=0}
SandboxVars={RadioMast=opts,ElecShutModifier=-1}
Perks={Electricity=1}
function getGameTime() return {getWorldAgeHours=function() return now end} end
function instanceof(v,kind) return v.kind==kind end
require "RadioMast_Service"
local rm=RadioMast
local old={x=4,y=5,z=0,name="Depot",owner="Sky",faction="Harbor",id="keep",cond=42,seq=4,pad={{x=1}},extra="untouched"}
local box={{id=4,text="read",d=2,read=true},{id=7,text="new",d=4},{id=12,text="queued"}}
rm.upgradeRecord(old,box)
assert(old.rmSchema==2 and old.seq==12 and old.unread==1)
assert(old.parts.transmitter==42 and old.cond==42 and old.pad[1].x==1)
assert(old.id=="keep" and old.owner=="Sky" and old.faction=="Harbor" and old.extra=="untouched")
assert(box[1].legacyRead and not box[2].read and not box[3].d)
old.parts.transmitter=68
rm.upgradeRecord(old,box)
assert(old.parts.transmitter==68,"repeated loads must preserve repairs")
local m={name="Depot",x=4,y=5,z=0}
rm.upgradeRecord(m)
assert(not m.upgrades.battery and m.style=="civilian" and m.cond==100)
local line=false
local square={haveElectricity=function() return line end}
function getCell() return {getGridSquare=function() return square end} end
local function source() return rm.powerSource({},square,m) end
rm.Core={key=function() return "4,5,0" end, findMast=function() return {} end, now=function() return now end,
    updateTower=function(t) t.on=rm.operating(source()) end}
local removed=0
function sendRemoveItemFromContainer(inv,it)
    assert(inv and not it:getContainer(),"keep the original container for replication")
    removed=removed+1
end
local function inventory()
    local items={}
    function items:size() return #self end
    function items:get(i) return self[i+1] end
    local inv={getItems=function() return items end}
    function inv:Remove(it)
        for i,v in ipairs(items) do
            if v==it then table.remove(items,i) v.container=nil return end
        end
        error("nonexistent part")
    end
    function inv:add(name,count)
        for i=1,count do
            items[#items+1]={container=self,getFullType=function() return "Base."..name end,
                getContainer=function(it) return it.container end,getCurrentUsesFloat=function() return .5 end}
        end
        return items[#items]
    end
    return inv
end
local pack,bag=inventory(),inventory()
local nested=pack:add("Bag",1)
nested.kind="InventoryContainer"
nested.getInventory=function() return bag end
local level=1
local player={getInventory=function() return pack end,getPerkLevel=function() return level end}
local function command(cmd,part)
    return rm.serviceCommand(player,m,cmd,{part=part,style=part})
end
assert(source()=="outage")
bag:add("CarBattery1",1)
pack:add("ElectricWire",1)
assert(not command("install","battery"))
level=2
assert(not command("install","battery"))
pack:add("Screwdriver",1)
assert(not command("install","battery") and removed==0)
bag:add("ElectricWire",1)
assert(command("install","battery") and removed==3 and m.chargeWh==600)
assert(source()=="battery" and m.on)
assert(not command("install","battery") and not command("install","unknown") and removed==3)
local data=rm.serviceData(m,player)
assert(data.power=="battery" and data.charge==50 and data.watts==250 and data.hours==2.4)
assert(rm.serviceData(m,player).charge==50 and m.chargeWh==600,"inspection must not drain charge")
rm.noteTransmission(m)
assert(rm.serviceData(m,player).watts==400)
now=now+1/60
rm.advanceMinute(m,source(),now)
assert(math.abs(m.chargeWh-(600-400/60))<.0001)
now=now+1
m.chargeWh=1
rm.advanceMinute(m,source(),now)
assert(source()=="outage" and m.chargeWh==0)
line=true
rm.advanceMinute(m,source(),now)
assert(m.chargeWh==2.5 and source()=="line")
m.chargeWh=1200
rm.advanceMinute(m,source(),now)
assert(m.chargeWh==1200)
bag:add("ElectronicsScrap",12)
bag:add("ElectricWire",8)
bag:add("RadioTransmitter",1)
bag:add("ScrapMetal",3)
bag:add("SheetMetal",2)
assert(not command("install","amplifier"))
level=4
for _,part in ipairs({"amplifier","armor","economizer"}) do assert(command("install",part)) end
assert(rm.radius(m)==22.5 and rm.loadWatts(m,now)==175)
assert(rm.signal(m,22.5,false)>0 and rm.signal(m,22.6,false)==0)
assert(rm.signal(m,5,true)<rm.signal(m,5,false))
assert(command("style","military") and not command("style","bogus") and m.style=="military")
m.parts.transmitter=0
m.cond=0
assert(source()=="broken" and rm.serviceData(m,player).diagnosis=="IGUI_RadioMast_Diag_transmitter")
local before=removed
assert(command("repair",nil) and m.cond==30 and removed-before==4 and m.on)
level=8
before=removed
assert(command("repair","transmitter") and m.cond==70 and removed-before==3)
assert(not command("repair","cabinet") and not command("repair","bad"))
opts.WearDays=1
local other={cond=100}
rm.upgradeRecord(other)
rm.advanceMinute(other,"line",now)
rm.advanceMinute(m,"line",now)
assert(m.parts.antenna>other.parts.antenna and m.parts.cabinet>m.parts.antenna)
assert(rm.signal(m,0,false)<100)
print("PASS: save upgrade, power, capacity, nested costs, upgrades, diagnostics, repairs and signal")
