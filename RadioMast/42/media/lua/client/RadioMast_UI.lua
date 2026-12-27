require "RadioMast_Config"
require "RadioMast_Styles"
require "RadioMast_Tuning"
require "RadioMast_Terminal"
require "RadioMast_Console"

local UI = RadioMastUI
local Shell = UI.Shell
local T, request, say = UI.tr, UI.request, UI.say

local function channel(msg)
    if msg.chan and msg.chan~="" then return T("Chan_"..msg.chan) end
    return T("Direct")
end

-- Each destination has its own draft. The first option is deliberately blank.
local Compose=Shell:derive("RMCompose")

function UI.openCompose(d,to)
    if UI.compose then UI.compose:close() end
    local box=Compose:new("compose",T("NewMessage"),660,421,d)
    box.prefs=UI.preferences(getPlayer())
    box.to=to or (box.prefs.last or {})[d.key] or ""
    box:show()
end

function Compose:createChildren()
    ISCollapsableWindow.createChildren(self)
    local d=self.data
    local top=self:face(UI.station(d.name,d.callsign,d.faction),"TX   /   "..T("NewMessage"))
    self.combo=self:menu(14,top,456,Compose.switch)
    self.favorite=self:key(478,top,168,T("Favorite"),Compose.toggleFavorite)
    self:destinations()
    self.text=self:entry(14,top+42,632,167,"",true)
    self.text:setMaxLines(12)
    self.text:setMaxTextLength(500)
    self.repeatMenu=self:menu(14,top+221,238)
    self.repeatMenu:addOptionWithData(T("Once"),0)
    if d.permissions.schedule then
        for _,interval in ipairs({1,3,6,12,24,48,72,168}) do
            self.repeatMenu:addOptionWithData(T("Every",interval),interval)
        end
    end
    self:label(266,top+221,380,T("DraftHint"))
    self.warning=self:label(14,top+261,630,"",true)
    self:key(14,top+301,180,T("Send"),Compose.send,"go")
    self:key(202,top+301,214,T("ClearDraft"),Compose.clearDraft,"danger")
    self:key(426,top+301,220,T("SaveClose"),Compose.close)
    self:load()
end

function Compose:destinations()
    self.combo:clear()
    self.combo:setSelected(0)
    for _,entry in ipairs(UI.recipients(self.data,self.prefs.favorites)) do
        self.combo:addOptionWithData(entry.label,entry.key)
    end
    self.combo:setSelectedData(self.to)
    self.to=self.combo:getSelectedData()
end

function Compose:load()
    local key=self.to
    local direct=key~="" and key~="*" and key~="private" and key~="sos" and key:sub(1,2)~="f:"
    self.favorite:setEnable(direct)
    UI.caption(self.favorite,T(self.prefs.favorites[key] and "Unfavorite" or "Favorite"))
    self.repeatMenu:setSelected(1)
    self.repeatMenu:setEnabled(self.data.permissions.schedule and key~="sos" and key~="")
    self.warning.text=(key=="sos" or key=="*") and T("PublicWarning") or ""
    self.text:setEditable(key~="")
    self.text:setText(UI.draft(self.prefs,self.data.key,key))
end

function Compose:toggleFavorite()
    local f=self.prefs.favorites
    f[self.to]=not f[self.to] or nil
    self:destinations()
    UI.caption(self.favorite,T(f[self.to] and "Unfavorite" or "Favorite"))
end

function Compose:save()
    if self.text and self.to~="" then
        self.prefs.last=self.prefs.last or {}
        self.prefs.last[self.data.key]=self.to
        UI.draft(self.prefs,self.data.key,self.to,self.text:getText())
    end
end

function Compose:switch()
    self:save()
    self.to=self.combo:getSelectedData()
    self:load()
end

function Compose:clearDraft()
    self.text:setText("")
    self:save()
end

function Compose:send()
    if self.to=="" then say(T("ChooseDestination")); return end
    local text=self.text:getText()
    if text:match("^%s*$") then say(T("WriteFirst")); return end
    self:save()
    local hours=self.repeatMenu:getSelectedData()
    local args={from=self.data.key,to=self.to,text=text,interval=hours>0 and hours or nil}
    local function transmit()
        if UI.compose~=self then return end
        UI.pending=args
        request("send",args)
    end
    if self.to=="*" or self.to=="sos" then UI.confirm(self,T("ConfirmPublic"),transmit)
    else transmit() end
end

function Compose:close()
    self:save()
    Shell.close(self)
end

local function sentOK()
    local tx=UI.pending
    UI.pending=nil
    if not tx then return end
    local box=UI.compose
    if box and box.data.key==tx.from and box.to==tx.to and box.text:getText()==tx.text then
        box:clearDraft()
        box:close()
    end
    local p=UI.preferences(getPlayer())
    if UI.draft(p,tx.from,tx.to)==tx.text then UI.draft(p,tx.from,tx.to,"") end
end

local Inbox=Shell:derive("RMInbox")

function UI.showInbox(data)
    local old=UI.inbox
    local box=Inbox:new("inbox",T("Terminal"),746,data.canRead and 551 or 203,data)
    if old and old.data.key==data.key then
        box.folder=old.folder
        box.query=old.search and old.search:getText() or ""
        box.mode=old.filter and old.filter:getSelectedData() or "all"
        box.restore=old.picked and old.picked.id
    end
    if UI.compose and (UI.compose.data.key~=data.key or not data.permissions.send) then UI.compose:close() end
    if UI.settings then UI.settings:close() end
    box:show()
end

function Inbox:createChildren()
    ISCollapsableWindow.createChildren(self)
    local d=self.data
    local rights=d.permissions
    local y=self:face(UI.station(d.name,d.callsign,d.faction),T("Condition",d.cond.."%"),d.cond)
    if d.canRead then
        self.folder=self.folder or "messages"
        if self.folder=="schedules" and not rights.manage then self.folder="messages" end
        self.folders=self:menu(14,y,164,Inbox.changeFolder)
        self.folders:addOptionWithData(T("Inbox"),"messages")
        self.folders:addOptionWithData(T("Outbox"),"sent")
        if rights.manage then self.folders:addOptionWithData(T("Schedules"),"schedules") end
        self.folders:setSelectedData(self.folder)
        self.search=self:entry(186,y,337,self.lineHeight,self.query or "")
        self.search:setPlaceholderText(T("Search"))
        self.search:setClearButton(true)
        self.filter=self:menu(531,y,201,Inbox.refresh)
        for _,mode in ipairs({"all","unread","pinned","direct","general","faction","private","sos"}) do
            local keys={all="All",unread="Unread",pinned="Pinned",direct="Direct"}
            self.filter:addOptionWithData(T(keys[mode] or "Chan_"..mode),mode)
        end
        self.filter:setSelectedData(self.mode or "all")
        self.listBox=self:list(14,y+41,718,139,Inbox.pick)
        self.body=self:entry(14,y+188,718,149,"",true,true)
        self.search.target=self
        self.search.onTextChangeFunction=Inbox.refresh
        self.reply=self:key(14,y+345,155,T("Reply"),Inbox.onReply)
        self.pinControl=self:key(177,y+345,155,T("Pin"),Inbox.onPin)
        self.delete=self:key(340,y+345,215,T("Delete"),Inbox.onDelete,"danger")
        self.rename=self:key(563,y+345,169,T("Rename"),Inbox.onRename)
        self.rename:setEnable(rights.rename==true)
        self.summary=self:label(14,y+435,710,"")
        self:refresh()
    else
        self:label(14,y,717,T("Private"),true)
        y=y-329
    end
    self:key(14,y+392,216,T("NewMessage"),Inbox.onCompose,"go"):setEnable(rights.send==true)
    self:key(238,y+392,213,T("Access"),Inbox.onAccess):setEnable(rights.grant or rights.manage or d.frequency~=nil)
    self:key(459,y+392,126,T("AdminRefresh"),Inbox.reload)
    self:key(593,y+392,139,T("Close"),Shell.close)
end

function Inbox:changeFolder()
    self.folder=self.folders:getSelectedData()
    self.filter:setSelected(1)
    self:refresh()
end

function Inbox:summaryLine()
    local rows=self.data[self.folder] or {}
    local unread,pinned=0,0
    for _,m in ipairs(rows) do
        if m.new then unread=unread+1 end
        if m.pinned then pinned=pinned+1 end
    end
    local parts={#self.listBox.items.." / "..#rows}
    if self.folder=="messages" then
        parts[#parts+1]="*  "..T("Unread").."  "..unread
        parts[#parts+1]="[+]  "..T("Pinned").."  "..pinned
    end
    parts[#parts+1]=(RadioMast.opt("NetworkFrequency")/1000).." MHz"
    self.summary.text=table.concat(parts,"       |       ")
end

function Inbox:refresh()
    local list=self.listBox
    if not list then return end
    list:clear()
    list:setYScroll(0)
    list.selected=-1
    self.picked=nil
    self.body:setText(T("NoMessages"))
    self.reply:setEnable(false)
    self.pinControl:setEnable(false)
    self.delete:setEnable(false)
    UI.caption(self.delete,T(self.folder=="schedules" and "StopSchedule" or "Delete"))
    local rows=UI.filtered(self.data[self.folder] or {},self.filter:getSelectedData(),self.search:getText())
    for i,m in ipairs(rows) do
        local flags=(m.pinned and "[+] " or "")..(m.new and "* " or "")
        local title=self.folder=="messages" and UI.station(m.from,m.callsign,m.faction) or (m.to or "")
        local time=m.nextAt or m.d or m.t
        local line=flags..UI.when(time).."   /   "..channel(m).."   /   "..title.."   /   "..(m.sender or "")
        list:addItem(line,m)
        if self.restore and m.id==self.restore then
            list.selected=i
            self:pick(m)
        end
    end
    self.restore=nil
    self:summaryLine()
    if #rows>0 and not self.picked then self.body:setText(T("PickFirst")) end
end

function Inbox:pick(m)
    self.picked=m
    local d=self.data
    local incoming=self.folder=="messages"
    self.reply:setEnable(incoming and d.permissions.send and m.fromKey~=nil)
    self.pinControl:setEnable(incoming and d.permissions.rename==true)
    UI.caption(self.pinControl,T(m.pinned and "Unpin" or "Pin"))
    self.delete:setEnable((incoming and d.permissions.rename==true) or self.folder=="schedules")
    local details=channel(m).."   /   "..(m.sender or "")
    if incoming then
        details=details.."   /   "..UI.station(m.from,m.callsign,m.faction).."\n"..T("SentAt",UI.when(m.t))
        if m.d and m.d-m.t>.05 then details=details.."   /   "..T("DeliveredAt",UI.when(m.d)) end
        if m.new then
            m.new=false
            local row=self.listBox.items[self.listBox.selected]
            if row then row.text=row.text:gsub("%* ","",1) end
            request("read",{key=d.key,id=m.id})
            self:summaryLine()
        end
    elseif self.folder=="sent" then
        details=details.."   /   "..(m.to or "").."\n"..T("Delivery",m.delivered or 0,m.queued or 0,m.failed or 0)
    else
        details=details.."   /   "..(m.to or "").."\n"..T("Every",m.interval).."   /   "..T("Next",UI.when(m.nextAt))
    end
    self.body:setText(details.."\n\n"..m.text)
    self.body:setYScroll(0)
end

function Inbox:onCompose() UI.openCompose(self.data) end
function Inbox:onReply()
    if self.picked then UI.openCompose(self.data,self.picked.fromKey) end
end
function Inbox:onPin()
    if self.picked then request("pin",{key=self.data.key,id=self.picked.id}) end
end
function Inbox:onDelete()
    if not self.picked then return end
    local stop=self.folder=="schedules"
    local args={key=self.data.key,id=self.picked.id}
    UI.confirm(self,T(stop and "ConfirmStop" or "ConfirmDelete"),function()
        request(stop and "cancel_schedule" or "delete",args)
    end)
end
function Inbox:onRename()
    local modal=ISTextBox:new(self:getX()+40,self:getY()+60,360,120,T("RenamePrompt"),self.data.name,self,
        function(w,b)
            if b.internal=="OK" then request("rename",{key=w.data.key,name=b.parent.entry:getText()}) end
        end)
    modal:initialise()
    modal:addToUIManager()
end
function Inbox:onAccess() UI.settingsWindow(self.data) end
function Inbox:reload()
    if UI.position then request("open",{key=UI.position}) end
end

function UI.chime()
    local p=getPlayer()
    if p then pcall(function() p:getEmitter():playSound("RadioMastAlert") end) end
end

Events.OnServerCommand.Add(function(module,command,args)
    if module~="RadioMast" then return end
    if command=="inbox" then UI.showInbox(args)
    elseif command=="sent" then
        sentOK()
        if args.count==0 then say(T("LiveOnly"))
        elseif args.queued and args.queued>0 then
            if args.count>1 then say(T("SentQueuedMany",args.count,args.queued))
            else say(T("SentQueued",args.to)) end
        elseif args.count>1 then say(T("SentMany",args.count))
        else say(T("Sent",args.to)) end
    elseif command=="scheduled" then
        sentOK()
        say(T("Scheduled",args.interval))
    elseif command=="alert" then
        UI.chime()
        local p=getPlayer()
        if p then p:setHaloNote(T("Alert",args.name),255,90,80,300) end
    elseif command=="net" then
        local p=args.playerNum and getSpecificPlayer(args.playerNum) or getPlayer()
        if not p or not RadioMast.receiveBroadcast(p,args.storm==true,args.frequency,args.quality) then return end
        local label=(args.sos and "SOS  " or "")..(args.callsign or args.tower).."  /  "..(args.quality or 100).."%"
        local line=T("NetLine",label,args.who,args.text)
        local r,g,b=.59,1,.73
        if args.sos then r,g,b=1,.67,.31 end
        if not pcall(p.addLineChatElement,p,line,r,g,b) then p:Say(line) end
    elseif command=="adminlist" or command=="adminpreview" then UI.showAdmin(args)
    elseif command=="service" then UI.showService(args)
    elseif command=="info" or command=="problem" then
        if command=="problem" then UI.pending=nil end
        say(getText(args.k,args.a1,args.a2))
    end
end)

local function isStaff()
    local lvl=string.lower(getAccessLevel and getAccessLevel() or "")
    return lvl=="admin" or lvl=="moderator" or (not isClient() and getDebug())
end

local offsets={}
for _,name in ipairs(RadioMast.SPRITE_LIST) do offsets[name]={0,0,0} end
for _,part in ipairs(RadioMast.PIECES) do
    offsets[part[4]]=part
    local lit=RadioMast.BEACON_LIT[part[4]]
    if lit then offsets[lit]=part end
end

function UI.mastKey(obj)
    local spr,sq=obj:getSprite(),obj:getSquare()
    if not spr or not sq then return end
    local name=spr:getName()
    local off=offsets[name] or offsets[RadioMast.basePiece(name)]
    if off then
        return (sq:getX()-off[1])..","..(sq:getY()-off[2])..","..(sq:getZ()-off[3])
    end
end

Events.OnFillWorldObjectContextMenu.Add(function(playerNum,context,worldObjects,test)
    if test then return end
    for _,obj in ipairs(worldObjects) do
        local key=UI.mastKey(obj)
        if key then
            local player=getSpecificPlayer(playerNum)
            context:addOption(getText("ContextMenu_RadioMast_Messages"),player,function(p)
                UI.position=key
                sendClientCommand(p,"RadioMast","open",{key=key})
            end)
            context:addOption(getText("ContextMenu_RadioMast_Service"),player,function(p)
                sendClientCommand(p,"RadioMast","service",{key=key})
            end)
            if RadioMast.opt("WearDays")>0 then
                context:addOption(getText("ContextMenu_RadioMast_Repair"),player,function(p)
                    ISTimedActionQueue.add(ISRepairRadioTower:new(p,key))
                end)
            end
            if isStaff() then
                context:addOption(getText("ContextMenu_RadioMast_Admin"),player,function(p)
                    sendClientCommand(p,"RadioMast","admin_list",{refresh=true})
                end)
            end
            return
        end
    end
end)
