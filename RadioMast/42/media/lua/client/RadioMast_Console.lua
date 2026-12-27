-- Station access, electrical diagnostics and administrative tools.
require "RadioMast_Terminal"
require "RadioMast_Equipment"
local UI=RadioMastUI
local Shell=UI.Shell
local T,request=UI.tr,UI.request
local Settings=Shell:derive("RMAccess")

function UI.settingsWindow(d)
    Settings:new("settings",T("Access"),690,449,d):show()
end

function Settings:createChildren()
    ISCollapsableWindow.createChildren(self)
    local d=self.data
    local y=self:face(UI.station(d.name,d.callsign,d.faction),T("Access"))
    if d.frequency then
        self:label(14,y,187,T("PrivateKHz"))
        self.freq=self:entry(209,y,124,self.lineHeight,tostring(d.frequency))
        self.freq:setOnlyNumbers(true)
        self.freq:setEditable(d.permissions.manage)
        self:key(341,y,146,T("Apply"),Settings.changeFrequency,"go"):setEnable(d.permissions.manage)
        self:key(495,y,181,T("Tune"),Settings.tune)
    else
        self:label(14,y,662,T("NoFaction"))
    end

    if d.permissions.grant then
        self:label(14,y+49,662,T("Roles"))
        self.rows=self:list(14,y+84,662,113,Settings.pick)
        local users={}
        for username in pairs(d.roles or {}) do users[#users+1]=username end
        table.sort(users)
        for _,name in ipairs(users) do
            self.rows:addItem(name.."    /    "..T("Rank_"..d.roles[name]),name)
        end
        self.user=self:entry(14,y+205,236,self.lineHeight,"")
        self.user:setPlaceholderText(T("Username"))
        self.user:setMaxTextLength(64)
        self.rank=self:menu(258,y+205,242,Settings.help)
        for _,role in ipairs({"default","reader","operator","editor","manager","blocked"}) do
            self.rank:addOptionWithData(T("Rank_"..role),role)
        end
        self:key(508,y+205,168,T("Apply"),Settings.changeRole,"go")
        self.summary=self:label(14,y+246,662,T("Rights_default"))
    else
        self:label(14,y+52,662,T("NoGrant"))
    end
    self:key(512,y+329,164,T("Close"),Shell.close)
end

function Settings:help()
    self.summary.text=T("Rights_"..self.rank:getSelectedData())
end
function Settings:pick(name)
    self.user:setText(name)
    self.rank:setSelectedData(self.data.roles[name])
    self:help()
end
function Settings:changeFrequency()
    request("frequency",{key=self.data.key,frequency=tonumber(self.freq:getText()) or 0})
end
function Settings:tune() RadioMast.tuneFaction(getPlayer(),self.data.frequency) end
function Settings:changeRole()
    local name=self.user:getText():gsub("^%s+",""):gsub("%s+$","")
    if name=="" then UI.say(T("Username")); return end
    local rank=self.rank:getSelectedData()
    UI.confirm(self,T("ConfirmRole",name,T("Rank_"..rank)),function()
        request("role",{key=self.data.key,username=name,role=rank})
    end)
end

local Service=Shell:derive("RMService")
function UI.showService(data)
    Service:new("service",T("Diagnostics"),784,562,data):show()
end

-- Bind each action to a single named part. The server rechecks position,
-- permissions, current condition and inventory when the timed action completes.
function Service:row(y,row,upgrade)
    local d=self.data
    local verb=upgrade and "install" or "repair"
    local text=upgrade and T("Fit") or T("Fix")
    local right=upgrade and d.canManage or (not upgrade and d.canService)
    local name=T("Part_"..row.id)
    if not upgrade and row.installed then name=name.."   "..row.cond.."%" end
    self:label(14,y,189,name,not upgrade and row.installed and row.cond<25)
    local cost=RadioMast.costText(row.cost)
    if upgrade and row.installed then cost=T("Installed")
    elseif not upgrade and not row.installed then cost=T("NotInstalled")
    elseif not upgrade and row.cond>=100 then cost=T("Full") end
    self:label(207,y,406,cost)
    local b=self:key(624,y,146,text,function(w)
        ISTimedActionQueue.add(ISRepairRadioTower:new(getPlayer(),w.data.key,row.id,verb))
    end,"go")
    b:setEnable(right and row.ready==true)
    b.tooltip=cost
end

function Service:createChildren()
    ISCollapsableWindow.createChildren(self)
    local d=self.data
    local y=self:face(d.name.."   /   "..T("Power_"..d.power),
        (d.transmitting and "TX " or "")..d.watts.." W  /  "..d.cond.."%",d.cond)
    self:label(14,y,472,getText(d.diagnosis),d.cond<25 or d.power=="outage")
    self:label(492,y,277,T("Reserve",d.charge,d.hours))
    y=y+37
    for _,row in ipairs(d.parts) do self:row(y,row,false); y=y+40 end
    y=y+10
    for _,row in ipairs(d.upgrades) do self:row(y,row,true); y=y+40 end
    y=y+16
    self.variant=self:menu(14,y,211)
    for _,name in ipairs({"civilian","military","survivor"}) do
        self.variant:addOptionWithData(T("Style_"..name),name)
    end
    self.variant:setSelectedData(d.style)
    self.variant:setEnabled(d.canManage)
    self:key(233,y,181,T("Restyle"),Service.restyle):setEnable(d.canManage)
    self:key(422,y,169,T("AdminRefresh"),Service.reload)
    self:key(599,y,171,T("Close"),Shell.close)
end
function Service:reload() request("service",{key=self.data.key}) end
function Service:restyle() request("style",{key=self.data.key,style=self.variant:getSelectedData()}) end

local Admin=Shell:derive("RMAdmin")
function UI.showAdmin(d)
    Admin:new("admin",T("AdminTitle"),784,530,d):show()
end

function Admin:createChildren()
    ISCollapsableWindow.createChildren(self)
    local d=self.data
    local y=self:face(T("AdminTitle"),d.token and T("Preview") or tostring(#d.towers))
    if d.token then self:label(14,y,754,T("AdminConfirmPurge",#d.towers),true); y=y+40 end
    self.towers=self:list(14,y,756,d.token and 296 or 171)
    for _,t in ipairs(d.towers) do
        local pos=string.format(" (%d, %d, %d)  ",t.x,t.y,t.z)
        local state=T(t.on and "AdminOn" or "AdminOff")
        local details=T("AdminStats",t.unread,t.count,t.cond.."%")
        self.towers:addItem(UI.station(t.name,t.callsign,t.faction)..pos..(t.owner or "").."  "..state..
            "   /   "..details..(t.gone and "  "..T("AdminGone") or ""),t)
    end
    self.towers.selected=-1
    if d.token then
        self:key(14,y+313,370,T("AdminPurge"),Admin.confirmPurge,"danger"):setEnable(#d.towers>0)
        self:key(392,y+313,378,T("Cancel"),Admin.reload)
        return
    end
    self:key(14,y+180,139,T("AdminTeleport"),Admin.teleport)
    self:key(161,y+180,144,T("AdminWipe"),Admin.wipe,"danger")
    self:key(313,y+180,195,T("AdminRemove"),Admin.remove,"danger")
    self:key(516,y+180,254,T("AdminPurge").." ...",Admin.preview,"danger")
    self:label(14,y+220,756,T("Audit"))
    local log=self:list(14,y+254,756,98)
    local audit=d.audit or {}
    for i=#audit,1,-1 do
        local e=audit[i]
        log:addItem(UI.when(e.t).."   /   "..e.actor.."    "..e.action.."    "..(e.target or "").."    "..e.count,e)
    end
    self:key(14,y+364,330,T("AdminSweep"),Admin.sweep,"danger")
    self:key(352,y+364,206,T("AdminRefresh"),Admin.reload)
    self:key(566,y+364,204,T("Close"),Shell.close)
end

function Admin:selected()
    local entry=self.towers.items[self.towers.selected]
    if not entry then UI.say(T("PickTower")); return nil end
    return entry.item
end
function Admin:reload() request("admin_list",{refresh=true}) end
function Admin:preview() request("admin_preview",{preview=true}) end
function Admin:confirmPurge()
    UI.confirm(self,T("AdminConfirmPurge",#self.data.towers),function()
        request("admin_purge",{token=self.data.token})
    end)
end
function Admin:wipe()
    local t=self:selected()
    if t then UI.confirm(self,T("ConfirmWipe",t.name),function() request("admin_wipe",{id=t.id}) end) end
end
function Admin:remove()
    local t=self:selected()
    if t then UI.confirm(self,T("AdminConfirmRemove",t.name),function() request("admin_remove",{id=t.id}) end) end
end
function Admin:sweep()
    UI.confirm(self,T("ConfirmSweep"),function() request("admin_sweep",{near=true}) end)
end
function Admin:teleport()
    local t=self:selected()
    if not t then return end
    local x,y,z=t.x+1,t.y+1,t.z
    if isClient() then
        SendCommandToServer("/teleportto "..x..","..y..","..z)
    else
        local p=getPlayer()
        p:setX(x+.5); p:setY(y+.5); p:setZ(z)
        p:setLastX(x+.5); p:setLastY(y+.5)
    end
end
