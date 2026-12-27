require "RadioMast_Config"
require "RadioMast_Weather"
require "RadioMast_Server"
require "RadioMast_Stations"

-- A client addresses a local cabinet by position. All other ordinary requests
-- use opaque IDs. Only the staff views below may publish world coordinates.
local Core = RadioMast.Core
local idFor = RadioMast.ensureStation
local now = Core.now
local K = "IGUI_RadioMast_"
local function mail()
    return ModData.getOrCreate("RadioMastMail")
end

local function reply(player, cmd, args)
    if isServer() then
        sendServerCommand(player, "RadioMast", cmd, args)
    else
        triggerEvent("OnServerCommand", "RadioMast", cmd, args)
    end
end

local function problem(player, key, value)
    reply(player, "problem", {k=K..key, a1=value})
end

local function trim(s)
    if type(s) ~= "string" then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Cache only registry keys. A move or removal invalidates a hit unless the
-- current record still matches. No player or world object is kept alive.
local locations = {}
local function byId(id, includeGone)
    if type(id) ~= "string" then return nil end
    local stations = Core.masts()
    local found = locations[id] and stations[locations[id]]
    if not found or found.id~=id then
        locations[id]=nil
        for k,m in pairs(stations) do
            if m.id==id then
                locations[id]=k
                found=m
                break
            end
        end
    end
    if found and found.id==id and (includeGone or not found.gone) then return found end
end

local function reachable(player, m, allowOffline)
    if not m or m.gone then problem(player,"Problem_NoTower") return end
    if math.floor(player:getZ()) ~= m.z or
        IsoUtils.DistanceTo(player:getX(),player:getY(),m.x+.5,m.y+.5) > 6 then
        problem(player,"Problem_TooFar")
        return
    end
    local sq = getCell():getGridSquare(m.x,m.y,m.z)
    local obj = sq and Core.findMast(sq)
    if not obj then problem(player,"Problem_NoTower") return end
    if not allowOffline then
        local ok, why = Core.mastPowered(obj,sq,m)
        if not ok then problem(player,why == "broken" and "Problem_Broken" or "Problem_NoPower") return end
    end
    idFor(m)
    return m
end

-- The cabinet clears on first acknowledgement. Every recipient retains
-- individual unread markers. Pre-expansion read mail stays read for everyone.
local function recount(m)
    local n = 0
    for _, msg in ipairs(mail()[idFor(m)] or {}) do
        if msg.d and not msg.read then n = n+1 end
    end
    m.unread = n
    local sq = getCell():getGridSquare(m.x,m.y,m.z)
    local obj = sq and Core.findMast(sq)
    if obj then Core.setAlert(obj,n>0 and m.on==true) end
end

local function announce(m,players)
    for _,p in ipairs(players) do
        if IsoUtils.DistanceTo(p:getX(),p:getY(),m.x+.5,m.y+.5) <= 25 then
            reply(p,"alert",{name=m.name or ""})
        end
    end
end

local function mastList()
    local out = {}
    for _,m in pairs(Core.masts()) do
        if not m.gone then
            local id = idFor(m)
            out[#out+1] = {key=id, name=m.name or "", callsign=m.callsign,
                           faction=m.faction or "", on=m.on==true}
        end
    end
    table.sort(out,function(a,b) return a.name < b.name end)
    return out
end

local function canSee(player,m,row)
    if row.chan~="private" then return true end
    return m.faction and m.faction==row.faction and m.faction==Core.factionNameOf(player)
end

local function sendInbox(player,m)
    local id = idFor(m)
    local perms = RadioMast.permissions(m,player)
    local messages, jobs, sent = {}, {}, {}
    perms.schedule=perms.manage and RadioMast.canSchedule(m,player:getUsername())
    if perms.read then
        for _,msg in ipairs(mail()[id] or {}) do
            if msg.d and canSee(player,m,msg) then
                local read = msg.legacyRead or (msg.read and not msg.readBy)
                    or (msg.readBy and msg.readBy[player:getUsername()])
                messages[#messages+1] = {id=msg.id, from=msg.from, fromKey=msg.fromKey, sender=msg.sender,
                    callsign=msg.callsign or "",
                    faction=msg.faction or "", t=msg.t, d=msg.d, text=msg.text, chan=msg.chan or "",
                    pinned=msg.pinned==true, new=not read}
            end
        end
        for _,row in ipairs(m.sent or {}) do
            if canSee(player,m,row) then sent[#sent+1]=row end
        end
    end
    if perms.manage then
        for _,job in ipairs(m.schedules or {}) do
            if canSee(player,m,job) then
                jobs[#jobs+1] = {id=job.id,to=job.label,chan=job.chan,text=job.text,interval=job.interval,
                                 nextAt=job.nextAt,sender=job.sender}
            end
        end
    end
    local frequency = nil
    if perms.read and m.faction and m.faction == Core.factionNameOf(player) then
        frequency = RadioMast.factionFrequency(m.faction)
    end
    reply(player,"inbox",{key=id,name=m.name or "",callsign=m.callsign,faction=m.faction or "",
        canRead=perms.read,permissions=perms,frequency=frequency,roles=perms.grant and m.roles or {},
        messages=messages,sent=sent,schedules=jobs,masts=mastList(),
        cond=math.floor(m.cond or 100),wears=RadioMast.opt("WearDays")>0})
end

-- Match the outgoing sequence when queued mail arrives or expires. History shows
-- the recipient label and aggregate counts without publishing recipient IDs.
local function receipt(msg, success, index)
    if not msg.tx or msg.d then return end
    local from
    if index then from = index[msg.fromKey] else from = byId(msg.fromKey,true) end
    if not from then return end
    for _,row in ipairs(from.sent or {}) do
        if row.id == msg.tx then
            row.queued = math.max(0,row.queued-1)
            if success then row.delivered=row.delivered+1 else row.failed=row.failed+1 end
            return
        end
    end
end

local function eraseMail(m)
    if not m.id then return end
    for _,msg in ipairs(mail()[m.id] or {}) do receipt(msg,false) end
    mail()[m.id] = nil
end
RadioMast.onMastRemoved = eraseMail

local function deliver(from, sender, faction, to, text, chan, tx, players)
    local id = idFor(to)
    local box = mail()[id] or {}
    mail()[id] = box
    -- Retain every pin. Reserve at least one slot for incoming traffic.
    local limit = math.max(1,RadioMast.opt("MaxMessages"))
    while #box >= limit do
        local victim, fallback
        for i,msg in ipairs(box) do
            if not msg.pinned then
                fallback = fallback or i
                if msg.chan ~= "sos" then victim=i break end
            end
        end
        victim = victim or fallback
        -- An administrator may have lowered the limit below existing pins.
        if not victim then break end
        receipt(box[victim],false)
        table.remove(box,victim)
    end
    to.seq = (to.seq or 0)+1
    local online = to.on == true
    box[#box+1] = {id=to.seq,from=from.name or "",fromKey=from.id,callsign=from.callsign,sender=sender,faction=faction,
                   chan=chan,t=now(),d=online and now() or nil,read=false,text=text,tx=tx}
    if online then
        recount(to)
        announce(to,players)
    end
    return online
end

-- Access is enforced for every receiving player, even if two factions have
-- selected the same frequency. A storm may add static, never drop the text.
local function announceNet(from, sender, text, chan, players)
    local private = chan=="private"
    local freq = private and RadioMast.factionFrequency(from.faction) or RadioMast.opt("NetworkFrequency")
    local storm = RadioMast.stormActive()
    for _,p in ipairs(players) do
        if not private or (Core.factionNameOf(p)==from.faction and RadioMast.permissions(from,p).read) then
            local quality = Core.signalAt(p:getX(),p:getY(),storm)
            if quality>0 and RadioMast.radioReceiver(p:getInventory(),freq) then
                reply(p,"net",{tower=from.name or "",who=sender,text=text,storm=storm,
                    callsign=from.callsign,quality=quality,frequency=freq,sos=chan=="sos",
                    playerNum=not isServer() and p:getPlayerNum() or nil})
            end
        end
    end
end

local function recipients(from, to)
    local targets, chan, label = {}, "", ""
    if to=="*" or to=="sos" then
        chan = to=="*" and "general" or "sos"
        label = to=="*" and "*" or "SOS"
        for _,m in pairs(Core.masts()) do
            if not m.gone and m~=from then targets[#targets+1] = m end
        end
    elseif to=="private" or string.sub(to,1,2)=="f:" then
        chan = to=="private" and "private" or "faction"
        label = to=="private" and from.faction or string.sub(to,3)
        if not label or label=="" then return nil end
        for _,m in pairs(Core.masts()) do
            if not m.gone and m~=from and m.faction==label then targets[#targets+1] = m end
        end
        if chan=="faction" and #targets==0 then return nil end
    else
        local one = byId(to)
        if not one or one==from then return nil end
        targets[1] = one
        label = one.name or ""
    end
    return targets,chan,label
end

local function transmit(from, sender, faction, text, targets, chan, label)
    idFor(from)
    from.txSeq = (from.txSeq or 0)+1
    local tx = from.txSeq
    local queued = 0
    local players = Core.onlinePlayers()
    for _,m in ipairs(targets) do
        if not deliver(from,sender,faction,m,text,chan,tx,players) then queued=queued+1 end
    end
    from.sent = from.sent or {}
    from.sent[#from.sent+1] = {id=tx,t=now(),text=text,to=label,chan=chan,count=#targets,queued=queued,
                             delivered=#targets-queued,failed=0,sender=sender,faction=faction}
    while #from.sent > RadioMast.opt("MaxMessages") do table.remove(from.sent,1) end
    if chan=="general" or chan=="sos" or chan=="private" then announceNet(from,sender,text,chan,players) end
    RadioMast.noteTransmission(from)
    return true,#targets,queued,label
end

-- Elapsed wall time controls spam. In-game time is deliberately used only for
-- recurring transmissions. The short history is server-local and never saved.
local limits, emergencies = {}, {}
local function canPost(m, username, to, text)
    local ms = getTimestampMs()
    local state = limits[username]
    local sos = to=="sos"
    if state then
        for _,item in ipairs(state.recent) do
            if ms-item.t<15000 and item.to==to and item.text==text then
                return false,"Problem_Duplicate"
            end
        end
    end
    local last = sos and math.max((state and state.sos) or -1, emergencies[idFor(m)] or -1)
        or (state and state.normal) or -1
    local wait = RadioMast.opt(sos and "SOSCooldown" or "SendCooldown") * 1000
    if last>=0 and ms-last<wait then
        return false,"Problem_Cooldown",math.ceil((wait-(ms-last))/1000)
    end
    return true
end

local function recordPost(m, username, to, text)
    local ms = getTimestampMs()
    local state = limits[username] or {recent={}}
    limits[username]=state
    if to=="sos" then
        state.sos = ms
        emergencies[m.id] = ms
    else
        state.normal = ms
    end
    state.recent[#state.recent+1] = {t=ms,to=to,text=text}
    while #state.recent>16 do table.remove(state.recent,1) end
end

local function send(m,player,to,text,interval)
    local perms = RadioMast.permissions(m,player)
    local username, faction = player:getUsername(),Core.factionNameOf(player)
    if not perms.send or (to=="private" and
        (not perms.read or not m.faction or m.faction~=faction)) then
        return false,"Problem_NotMine"
    end
    if type(to)~="string" or #to>128 then return false,"Problem_PickOther" end
    text = trim(text)
    if text=="" then return false,"Problem_EmptyMessage" end
    if #text>500 then return false,"Problem_LongMessage" end
    local ok,why,seconds = canPost(m,username,to,text)
    if not ok then return false,why,seconds end
    local targets,chan,label = recipients(m,to)
    if not targets then return false,"Problem_NoRecipients" end
    if interval and interval~=0 then
        if not perms.manage or not RadioMast.canSchedule(m,username) then return false,"Problem_NotMine" end
        if to=="sos" or type(interval)~="number" or interval%1~=0 or interval<1 or interval>168 then
            return false,"Problem_Interval"
        end
        m.schedules = m.schedules or {}
        if #m.schedules>=RadioMast.opt("MaxSchedules") then return false,"Problem_ScheduleLimit" end
        for _,job in ipairs(m.schedules) do
            if job.to==to and job.text==text then return false,"Problem_Duplicate" end
        end
        m.jobSeq = (m.jobSeq or 0)+1
        m.schedules[#m.schedules+1] = {id=m.jobSeq,interval=interval,nextAt=now()+interval,
            text=text,sender=username,faction=faction,to=to,label=label,chan=chan}
        recordPost(m,username,to,text)
        return true,"scheduled",m.jobSeq
    end
    recordPost(m,username,to,text)
    return transmit(m,username,faction,text,targets,chan,label)
end

local function runJobs(m)
    local jobs = m.schedules
    if not jobs then return end
    local t = now()
    for i=math.min(#jobs,RadioMast.opt("MaxSchedules")),1,-1 do
        local job=jobs[i]
        if not RadioMast.canSchedule(m,job.sender) or (job.chan=="private" and m.faction~=job.faction) then
            table.remove(jobs,i)
        elseif job.nextAt<=t then
            -- One transmission on recovery. Skip missed slots without drifting.
            job.nextAt=job.nextAt+(1+math.floor((t-job.nextAt)/job.interval))*job.interval
            local targets,chan,label = recipients(m,job.to)
            if targets and chan~="sos" and (chan~="private" or m.faction==job.faction) then
                transmit(m,job.sender,job.faction,job.text,targets,chan,label)
            end
        end
    end
end

local function updateMessage(player,m,command,id)
    local perms = RadioMast.permissions(m,player)
    if not perms.read or (command~="read" and not perms.rename) then
        problem(player,"Problem_Private")
        return
    end
    local box = mail()[m.id] or {}
    local pins = 0
    for _,msg in ipairs(box) do if msg.pinned then pins=pins+1 end end
    for i,msg in ipairs(box) do
        if msg.id==id and msg.d and canSee(player,m,msg) then
            if command=="read" then
                if not msg.legacyRead and not (msg.read and not msg.readBy) then
                    msg.readBy = msg.readBy or {}
                    msg.readBy[player:getUsername()] = true
                    local wasNew = not msg.read
                    msg.read=true
                    if wasNew then recount(m) end
                end
                return
            elseif command=="pin" then
                if not msg.pinned and pins>=RadioMast.opt("MaxMessages")-1 then
                    problem(player,"Problem_PinLimit")
                    return
                end
                msg.pinned = not msg.pinned
            else
                table.remove(box,i)
                recount(m)
            end
            break
        end
    end
    sendInbox(player,m)
end

local function configure(player,m,command,args)
    local perms = RadioMast.permissions(m,player)
    if command=="rename" and perms.rename then
        local name = trim(args.name)
        if name=="" or #name>24 then problem(player,"NeedName") return end
        m.name=name
    elseif command=="frequency" and perms.manage and m.faction==Core.factionNameOf(player) then
        if not RadioMast.setFactionFrequency(m.faction,args.frequency) then
            problem(player,"Problem_Frequency")
            return
        end
    elseif command=="role" and perms.grant then
        if not RadioMast.setRole(m,trim(args.username),args.role) then
            problem(player,"Problem_Role")
            return
        end
        RadioMast.audit(player,"role",m.callsign.." / "..trim(args.username).." / "..args.role,1)
    elseif command=="cancel_schedule" and perms.manage then
        local jobs=m.schedules or {}
        for i,job in ipairs(jobs) do
            if job.id==args.id and canSee(player,m,job) then table.remove(jobs,i) break end
        end
    else
        problem(player,"Problem_NotMine")
        return
    end
    sendInbox(player,m)
end

-- A preview is scoped to a staff account and valid for 60 seconds. Re-scan
-- before applying it. A renamed, newly placed or moved tower requires review.
local previews = {}
local function unnamed(m)
    return m.name==nil or m.name=="" or m.name=="Unnamed tower"
end

local function staffRows(onlyUnnamed)
    local out = {}
    for _,m in pairs(Core.masts()) do
        if not onlyUnnamed or unnamed(m) then
            local id = idFor(m)
            out[#out+1] = {id=id,callsign=m.callsign,name=m.name or "",faction=m.faction or "",owner=m.owner or "",
                on=m.on==true,unread=m.unread or 0,count=#(mail()[id] or {}),cond=math.floor(m.cond or 100),
                gone=m.gone~=nil,x=m.x,y=m.y,z=m.z,seq=m.seq or 0,txSeq=m.txSeq or 0}
        end
    end
    table.sort(out,function(a,b)
        if a.name==b.name then return a.id<b.id end
        return a.name<b.name
    end)
    return out
end

local function sameTargets(a,b)
    if #a~=#b then return false end
    for i,row in ipairs(a) do
        local other=b[i]
        if row.id~=other.id or row.name~=other.name or row.count~=other.count or row.owner~=other.owner
            or row.seq~=other.seq or row.txSeq~=other.txSeq
            or row.x~=other.x or row.y~=other.y or row.z~=other.z or row.gone~=other.gone then return false end
    end
    return true
end

local function admin(player,command,args)
    if not RadioMast.isStaff(player) then problem(player,"Problem_AdminOnly") return end
    local username = player:getUsername()
    if command=="admin_preview" then
        local rows = staffRows(true)
        local token = tostring(ZombRand(2147483647))
        previews[username]={token=token,rows=rows,expires=getTimestampMs()+60000}
        reply(player,"adminpreview",{towers=rows,token=token})
        return
    elseif command=="admin_purge" then
        local preview = previews[username]
        previews[username]=nil
        if not preview or preview.token~=args.token or getTimestampMs()>preview.expires
            or not sameTargets(preview.rows,staffRows(true)) then
            problem(player,"Problem_StalePreview")
            return
        end
        for _,row in ipairs(preview.rows) do
            local m=byId(row.id,true)
            if m then
                RadioMast.audit(player,command,m.callsign,row.count)
                Core.removeTower(m)
            end
        end
        reply(player,"info",{k=K.."AdminPurged",a1=#preview.rows})
    elseif command=="admin_wipe" or command=="admin_remove" then
        local m=byId(args.id,true)
        if not m then problem(player,"Problem_NoTower") return end
        RadioMast.audit(player,command,m.callsign,#(mail()[m.id] or {}))
        if command=="admin_wipe" then
            eraseMail(m)
            m.sent={}
            recount(m)
        else
            Core.removeTower(m)
        end
    elseif command=="admin_sweep" then
        local n = Core.sweepStray(player,40)
        RadioMast.audit(player,command,"",n)
        reply(player,"info",{k=K.."AdminSweepDone",a1=n})
    elseif command~="admin_list" then
        return
    end
    reply(player,"adminlist",{towers=staffRows(false),audit=RadioMast.auditLog()})
end

local function service(player,m,command,args)
    local perms=RadioMast.permissions(m,player)
    if command~="service" then
        if not perms.service or (command~="repair" and not perms.manage) then
            problem(player,"Problem_NotMine")
            return
        end
        local ok,key,value=RadioMast.serviceCommand(player,m,command,args)
        if key then reply(player,ok and "info" or "problem",{k=key,a1=value}) end
    end
    local data=RadioMast.serviceData(m,player)
    data.key=Core.key(m.x,m.y,m.z)
    data.canManage=perms.manage
    data.canService=perms.service
    reply(player,"service",data)
end

local function onClientCommand(module,command,player,args)
    if module~="RadioMast" or type(command)~="string" then return end
    if type(args)~="table" then args={} end
    if command=="place" then return end
    if string.sub(command,1,6)=="admin_" then
        admin(player,command,args)
    elseif command=="open" or command=="service" or command=="repair" or command=="install" or command=="style" then
        local station = type(args.key)=="string" and Core.masts()[args.key] or nil
        local m=reachable(player,station,command~="open")
        if not m then return end
        if command=="open" then sendInbox(player,m) else service(player,m,command,args) end
    elseif command=="send" then
        local m=reachable(player,byId(args.from))
        if not m then return end
        local ok,n,queued,label=send(m,player,args.to,args.text,args.interval)
        if not ok then problem(player,n,queued) return end
        if n=="scheduled" then
            reply(player,"scheduled",{id=queued,interval=args.interval})
        else
            reply(player,"sent",{to=label,count=n,queued=queued})
        end
        sendInbox(player,m)
    elseif command=="read" or command=="pin" or command=="delete" then
        local m=reachable(player,byId(args.key))
        if m then updateMessage(player,m,command,args.id) end
    elseif command=="rename" or command=="frequency" or command=="role" or command=="cancel_schedule" then
        local m=reachable(player,byId(args.key))
        if m then configure(player,m,command,args) end
    end
end

local function tick()
    local index={}
    locations={}
    for k,m in pairs(Core.masts()) do
        local id=idFor(m)
        index[id]=m
        locations[id]=k
    end
    local players
    local boxes=mail()
    for _,m in pairs(index) do
        if not m.gone and m.on==true then
            local arrived=false
            for _,msg in ipairs(boxes[m.id] or {}) do
                if not msg.d then
                    receipt(msg,true,index)
                    msg.d=now()
                    arrived=true
                end
            end
            if arrived then
                players=players or Core.onlinePlayers()
                recount(m)
                announce(m,players)
            end
            runJobs(m)
        end
    end
    local ms=getTimestampMs()
    for user,state in pairs(limits) do
        if ms-math.max(state.normal or 0,state.sos or 0)>3600000 then limits[user]=nil end
    end
    for id,t in pairs(emergencies) do if ms-t>3600000 then emergencies[id]=nil end end
    for user,preview in pairs(previews) do if ms>preview.expires then previews[user]=nil end end
end

Events.OnClientCommand.Add(onClientCommand)
Events.EveryOneMinute.Add(tick)
RadioMast.Network={send=send,tick=tick,onCommand=onClientCommand}
