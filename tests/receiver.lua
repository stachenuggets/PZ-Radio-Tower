-- The client checks the exact tuned receiver before showing public or private text.
local lua="RadioMast/42/media/lua/"
package.path=lua.."shared/?.lua;"..lua.."client/?.lua;"..package.path
package.loaded["RadioCom/ISRadioAction"]=true
Events={OnFillInventoryObjectContextMenu={Add=function() end}}
function instanceof(obj,kind) return obj.kind==kind end
function getText(id) return id end
local actions={}
ISTimedActionQueue={add=function(a) actions[#actions+1]=a end}
ISRadioAction={new=function(_,cmd,p,item,freq) return {cmd=cmd,item=item,freq=freq} end}
require "RadioMast_Tuning"
local function inventory(items)
    items.get=function(self,i) return self[i+1] end
    items.size=function(self) return #self end
    return {getItems=function() return items end,containsRecursive=function() return true end}
end
local function radio(max)
    local device={power=1,on=false,freq=127500,volume=.5}
    function device:getMinChannelRange() return 10000 end
    function device:getMaxChannelRange() return max end
    function device:getPower() return self.power end
    function device:getChannel() return self.freq end
    function device:getDeviceVolume() return self.volume end
    function device:getIsTwoWay() return true end
    function device:getIsTelevision() return false end
    function device:getIsTurnedOn() return self.on end
    function device:getHeadphoneType() return -1 end
    function device:playSoundLocal(name) self.sound=name end
    return {getDeviceData=function() return device end},device
end
local item,dd=radio(150000)
local short,public=radio(128000)
local bag={kind="InventoryContainer",getInventory=function() return inventory({item}) end}
local p={getInventory=function() return inventory({short,bag}) end,
    Say=function(self,s) self.text=s end,setHaloNote=function(self,s) self.note=s end}
local rm=RadioMast
assert(rm.tuneFaction(p,128500) and #actions==2)
assert(actions[1].item==item and actions[1].cmd=="ToggleOnOff")
assert(actions[2].item==item and actions[2].freq==128500)
public.on=true
assert(not rm.receiveBroadcast(p,false,128500,87))
dd.on=true
dd.freq=128500
assert(rm.receiveBroadcast(p,false,128500,87) and dd.sound=="RadioZap" and not public.sound)
assert(rm.receiveBroadcast(p,false,128500,20) and dd.sound=="RadioStatic" and p.note=="IGUI_RadioMast_WeakSignal")
assert(rm.receiveBroadcast(p,true,128500,70) and p.note=="IGUI_RadioMast_Interference")
dd.volume=0
assert(not rm.receiveBroadcast(p,true,128500,70))
assert(rm.receiveBroadcast(p,false) and public.sound=="RadioZap")
assert(not rm.tuneFaction(p,180000) and p.text=="IGUI_RadioMast_NeedReceiver" and #actions==2)
print("PASS: nested faction tuning, muted receivers, public isolation and weak-signal static")
