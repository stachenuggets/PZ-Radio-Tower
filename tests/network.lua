-- Run with lua tests/network.lua from the repository root. Use real mail
-- callbacks with fake world, player and transport boundaries.
local path = "RadioMast/42/media/lua/"
package.path = path.."shared/?.lua;"..path.."server/?.lua;"..package.path
require "RadioMast_Config"
package.loaded.RadioMast_Server = true
local t, ms, nextID = 20, 5000, 0
local storage, towers, clients, events = {}, {}, {}, {}
local function key(x,y,z) return x..","..y..","..z end
local function event()
    local listener={}
    listener.Add=function(f) listener.call=f end
    return listener
end
Events = {OnClientCommand=event(),EveryOneMinute=event()}
ModData = {getOrCreate=function(name) storage[name]=storage[name] or {} return storage[name] end}
SandboxVars = {RadioMast={MaxMessages=5}}
function ZombRand() nextID=nextID+1 return nextID end
function getTimestampMs() return ms end
function isServer() return true end
function isClient() return false end
function sendServerCommand(player,module,cmd,args)
    assert(module=="RadioMast")
    events[player]=events[player] or {}
    events[player][cmd]=args
end
function getCell() return {getGridSquare=function(_,x,y,z) return towers[key(x,y,z)] end} end
IsoUtils={DistanceTo=function(x,y,a,b) return math.sqrt((x-a)^2+(y-b)^2) end}
Faction={getPlayerFaction=function(p) return {getOwner=function() return p.faction=="East" and "Leader" or "WestBoss" end} end}
function Faction.getFaction(name)
    return {
        isOwner=function(_,username) return name=="East" and username=="Leader" end,
        isMember=function(_,username)
            for _,p in ipairs(clients) do if p.name==username and p.faction==name then return true end end
            return false
        end
    }
end
local function station(x,name,owner,faction)
    local m={x=x,y=0,z=0,owner=owner,faction=faction,name=name,on=true,cond=100}
    m.position=key(x,0,0)
    towers[m.position]=m
    return m
end
local function player(name,faction,x,access)
    local p={name=name,faction=faction,x=x}
    function p:getUsername() return self.name end
    function p:getX() return self.x+.5 end
    function p:getY() return .5 end
    function p:getZ() return 0 end
    function p:getInventory() return self end
    function p:getAccessLevel() return access or "none" end
    clients[#clients+1]=p
    return p
end
local function command(p,cmd,args)
    events={}
    Events.OnClientCommand.call("RadioMast",cmd,p,args)
    return events[p] or {}
end
local function open(p,m) return command(p,"open",{key=m.position}).inbox end
local function advance(seconds,hours) ms=ms+seconds*1000 t=t+(hours or 0) end
local function tick() Events.EveryOneMinute.call() end
local function send(p,m,to,text,interval)
    return command(p,"send",{from=m.id,to=to,text=text,interval=interval})
end
local function denied(response,why)
    assert(response.problem, "expected a refusal for "..why)
    assert(response.problem.k=="IGUI_RadioMast_Problem_"..why,response.problem.k)
end
local function remove(m)
    RadioMast.onMastRemoved(m)
    towers[m.position]=nil
end
RadioMast.Core={
    masts=function() return towers end,
    onlinePlayers=function() return clients end,
    now=function() return t end,
    key=key, findMast=function(sq) return sq end,
    factionNameOf=function(p) return p.faction end,
    setAlert=function(sq,value) sq.alert=value end,
    mastPowered=function(obj) return obj.on,obj.cond<=0 and "broken" or "power" end,
    signalAt=function(x,y,storm) return x>70 and 0 or (storm and 49 or 95) end,
    removeTower=remove, sweepStray=function() return 3 end
}
RadioMast.noteTransmission=function(m) m.draw=(m.draw or 0)+1 end
RadioMast.serviceData=function(m) return {style=m.style} end
RadioMast.serviceCommand=function(_,m,cmd,args)
    m.changed=cmd
    if cmd=="style" then m.style=args.style end
    return true,"Success"
end
require "RadioMast_Mail"
local storm=false
RadioMast.stormActive=function() return storm end
RadioMast.radioReceiver=function(p,freq) return p.freq==freq end

local a = station(0,"Knox","Anna","East")
local b = station(20,"East Substation","Bob","East")
local c = station(40,"Foxtrot","Carlos","West")
local ann = player("Anna","East",0)
local bob = player("Bob","East",20)
local cam = player("Carlos","West",40)
local guest = player("Visitor",nil,0)
local ed = player("Ed","East",20)
local boss = player("Leader","East",20)
local admin = player("Staff",nil,0,"admin")
local remote = player("Distant","East",100)
local aView = open(ann,a)
local id = a.id
assert(aView.callsign==a.callsign and b.callsign~=a.callsign and #aView.masts==3)
assert(aView.permissions.grant and aView.permissions.manage)
for _,row in ipairs(aView.masts) do assert(not row.x and not row.y and not row.z and not row.frequency) end
assert(open(ann,a).key==id and RadioMast.ensureStation(a)==id)
denied(command(ann,"open",{key=b.position}),"TooFar")
denied(command(ann,"open",{key="missing"}),"NoTower")
assert(not open(guest,a).canRead and open(guest,a).permissions.send)

-- Reading is per user. Opening the terminal never acknowledges any message.
local s = send(ann,a,b.id,"Bridge watch")
assert(s.sent.count==1 and s.sent.queued==0 and a.draw==1)
assert(s.inbox.sent[1].delivered==1 and s.inbox.sent[1].to==b.name)
assert(open(bob,b).messages[1].new and b.alert and b.unread==1)
assert(open(bob,b).messages[1].callsign==a.callsign)
assert(open(ed,b).messages[1].new and b.unread==1)
command(bob,"read",{key=b.id,id=1})
assert(not b.alert and not open(bob,b).messages[1].new and open(ed,b).messages[1].new)
assert(not open(ed,b).messages[1].readBy)
denied(command(ed,"pin",{key=b.id,id=1}),"Private")
assert(command(bob,"pin",{key=b.id,id=1}).inbox.messages[1].pinned)
denied(send(ann,a,b.id,"Bridge watch"),"Duplicate")
denied(send(ann,a,b.id,"Another"),"Cooldown")
denied(send(ann,a,b.id,string.rep("x",501)),"LongMessage")
advance(4)
denied(send(ann,a,a.id,"Loop"),"NoRecipients")
for i=1,7 do
    advance(4)
    assert(send(ann,a,b.id,"Check "..i).sent)
end
local box=open(bob,b).messages
assert(#box==5 and box[1].pinned and box[1].id==1 and box[5].id==8)
assert(#open(ann,a).sent==5)
assert(not command(bob,"pin",{key=b.id,id=1}).inbox.messages[1].pinned)
assert(#command(bob,"delete",{key=b.id,id=1}).inbox.messages==4)

-- Offline delivery, failed delivery and owner-only actions.
advance(4)
b.on=false
local queued=send(ann,a,b.id,"Deferred")
assert(queued.sent.queued==1 and queued.inbox.sent[5].queued==1)
denied(command(bob,"open",{key=b.position}),"NoPower")
denied(command(ed,"repair",{key=b.position}),"NotMine")
local status=command(bob,"service",{key=b.position}).service
assert(status.canService and status.canManage and status.key==b.position)
assert(command(bob,"repair",{key=b.position}).info and b.changed=="repair")
assert(command(bob,"install",{key=b.position,part="battery"}).info and b.changed=="install")
assert(command(bob,"style",{key=b.position,style="military"}).service.style=="military")
b.on=true
tick()
local receipt=open(ann,a).sent[5]
assert(receipt.queued==0 and receipt.delivered==1 and b.alert)
tick()
assert(receipt.delivered==1)
c.on=false
advance(4)
assert(send(ann,a,c.id,"Queued removal").sent.queued==1)
command(admin,"admin_wipe",{id=c.id})
assert(open(ann,a).sent[5].failed==1 and open(ann,a).sent[5].queued==0)
c.on=true

-- A role expires outside its faction. Managers cannot appoint managers.
local function role(who,value)
    return command(who,"role",{key=b.id,username="Ed",role=value})
end
denied(role(ed,"manager"),"NotMine")
assert(role(boss,"reader").inbox.roles.Ed=="reader")
denied(send(ed,b,a.id,"Reject"),"NotMine")
role(bob,"operator")
assert(open(ed,b).permissions.send)
denied(command(ed,"rename",{key=b.id,name="Nope"}),"NotMine")
role(bob,"editor")
assert(command(ed,"rename",{key=b.id,name="New East"}).inbox.name=="New East")
assert(command(ed,"repair",{key=b.position}).info)
denied(command(ed,"install",{key=b.position}),"NotMine")
role(bob,"manager")
assert(open(ed,b).permissions.manage and not open(ed,b).permissions.grant)
ed.faction="West"
assert(not open(ed,b).canRead and not open(ed,b).permissions.manage)
ed.faction="East"
role(bob,"blocked")
assert(not open(ed,b).canRead and not open(ed,b).permissions.send)
role(bob,"default")
assert(open(ed,b).canRead and not open(ed,b).permissions.manage)
SandboxVars.RadioMast.AllowGuestSend=false
denied(send(guest,a,b.id,"No guest traffic"),"NotMine")
SandboxVars.RadioMast.AllowGuestSend=true

-- Same-frequency outsiders and out-of-range listeners never receive private traffic.
denied(command(bob,"frequency",{key=b.id,frequency=127500}),"Frequency")
assert(command(bob,"frequency",{key=b.id,frequency=133700}).inbox.frequency==133700)
assert(open(ann,a).frequency==133700 and not open(guest,a).frequency)
bob.freq,cam.freq,remote.freq=133700,133700,133700
storm=true
advance(4)
assert(send(ann,a,"private","Private channel").sent.count==1)
assert(events[bob].net.quality==49 and events[bob].net.frequency==133700 and events[bob].net.storm)
assert(not (events[cam] and events[cam].net) and not (events[remote] and events[remote].net))
assert(#open(cam,c).messages==0)
local staffView=open(admin,a)
assert(not staffView.frequency)
for _,row in ipairs(staffView.sent) do assert(row.chan~="private") end
admin.x=20
for _,row in ipairs(open(admin,b).messages) do assert(row.chan~="private") end
admin.x=0
denied(send(guest,a,"private","Denied"),"NotMine")
storm=false
bob.freq,cam.freq,remote.freq=127500,127500,127500
advance(4)
assert(send(ann,a,"*","All clear").sent.count==2)
assert(events[cam].net.quality==95 and not events[cam].net.sos)
assert(send(ann,a,"sos","Ambulance").sent and events[cam].net.sos)
denied(send(guest,a,"sos","Repeat"),"Cooldown")
advance(121)
assert(send(ann,a,"sos","Follow-up").sent)
denied(send(ann,a,"sos","Repeat later",4),"Cooldown")
advance(121)
denied(send(ann,a,"sos","Repeat later",4),"Interval")
assert(send(ann,a,"f:West","West only").sent.count==1)

-- Never queue a burst on power recovery. One recurrence per elapsed window.
advance(4)
local job=send(ann,a,b.id,"Daily check",24)
assert(job.scheduled.interval==24 and #job.inbox.schedules==1)
advance(20)
denied(send(ann,a,b.id,"Daily check",24),"Duplicate")
local before=a.draw
a.on=false
advance(120,73)
tick()
assert(a.draw==before)
a.on=true
tick()
tick()
assert(a.draw==before+1 and a.schedules[1].nextAt==t+23)
assert(#command(ann,"cancel_schedule",{key=a.id,id=job.scheduled.id}).inbox.schedules==0)

-- The server checks membership at dispatch, even when the creator is offline.
role(bob,"manager")
assert(send(ed,b,"private","East roster",1).scheduled)
admin.x=20
local adminView=open(admin,b)
assert(not next(adminView.roles) and #adminView.schedules==0 and not adminView.frequency)
ed.faction="West"
local draw=b.draw
advance(10,2)
tick()
assert(b.draw==draw and #b.schedules==0)
admin.x=0

-- Bulk removal requires a recent account-scoped snapshot with matching targets.
local unnamed=station(50,"Unnamed tower","u")
local real=station(51,"Unnamed Creek","u")
denied(command(guest,"admin_preview"),"AdminOnly")
denied(command(admin,"admin_purge",{all=true}),"StalePreview")
local preview=command(admin,"admin_preview").adminpreview
assert(#preview.towers==1 and preview.towers[1].id==unnamed.id)
unnamed.name="Relay"
denied(command(admin,"admin_purge",{token=preview.token}),"StalePreview")
assert(towers[unnamed.position])
unnamed.name=""
preview=command(admin,"admin_preview").adminpreview
advance(61)
denied(command(admin,"admin_purge",{token=preview.token}),"StalePreview")
preview=command(admin,"admin_preview").adminpreview
local audit=command(admin,"admin_purge",{token=preview.token}).adminlist.audit
assert(not towers[unnamed.position] and towers[real.position])
assert(audit[#audit].actor=="Staff" and audit[#audit].action=="admin_purge" and not audit[#audit].text)
denied(command(admin,"admin_purge",{token=preview.token}),"StalePreview")
assert(command(admin,"admin_sweep").info.a1==3)
command(admin,"admin_remove",{id=real.id})
assert(not towers[real.position])
print("PASS: callsigns, permissions, receipts, private radio, SOS, cooldowns, schedules, service, staff preview and audit")
