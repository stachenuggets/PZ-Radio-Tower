require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISTextEntryBox"
require "ISUI/ISScrollingListBox"
require "ISUI/ISTextBox"
require "ISUI/ISModalDialog"

-- Local station controls. Only user preferences and unsent text belong to
-- the character. Messages, roles, callsigns and service costs come from the server.
RadioMastUI = RadioMastUI or {}
local UI = RadioMastUI
local function rgb(r,g,b) return {r=r, g=g, b=b, a=1} end
local screen = rgb(.021,.068,.052)
local panel = rgb(.12,.16,.15)
local seam = rgb(.27,.38,.34)
local mint = rgb(.59,1,.73)
local white = rgb(.91,.97,.89)
local amber = rgb(1,.75,.38)
local selected = rgb(.15,.34,.23)
local small = UIFont.Small

function UI.tr(key,a,b,c)
    local id="IGUI_RadioMast_"..key
    if c~=nil then return getText(id,a,b,c) end
    if b~=nil then return getText(id,a,b) end
    if a~=nil then return getText(id,a) end
    return getText(id)
end

function UI.when(hours)
    local mins = math.floor((hours or 0) * 60 + 0.00001)
    return UI.tr("DayTime", math.floor(mins/1440)+1,
        string.format("%02d",math.floor(mins/60)%24),string.format("%02d",mins%60))
end

function UI.station(name, callsign, faction)
    local prefix = callsign and callsign~="" and ("["..callsign.."]  ") or ""
    return prefix..(name or "")..(faction and faction~="" and ("  /  "..faction) or "")
end

function UI.request(command, args)
    sendClientCommand(getPlayer(), "RadioMast", command, args)
end

function UI.say(text)
    if getPlayer() then getPlayer():Say(text) end
end

function UI.preferences(player)
    local data = player:getModData()
    if not data.RadioMastTerminal then
        data.RadioMastTerminal = {drafts={}, favorites={}}
    end
    return data.RadioMastTerminal
end

-- Keep drafts separate by both endpoints. Changing a recipient must never
-- turn an unsent private message into a public broadcast.
function UI.draft(prefs, station, recipient, body)
    if not recipient or recipient=="" then return "" end
    local box = prefs.drafts[station]
    if body~=nil then
        if not box then box={}; prefs.drafts[station]=box end
        if body:match("^%s*$") then box[recipient]=nil else box[recipient]=body end
    end
    return box and box[recipient] or ""
end

function UI.recipients(d, favorites)
    local choices, factions, seen = {}, {}, {}
    local function add(label, key) choices[#choices+1]={label=label,key=key} end
    add(UI.tr("ChooseDestination"), "")
    for pass=1,2 do
        local wantFav=pass==1
        for _,m in ipairs(d.masts or {}) do
            if m.key~=d.key and (favorites[m.key]==true)==wantFav then
                local label = UI.station(m.name,m.callsign,m.faction)
                if not m.on then label=label.." "..UI.tr("Offline") end
                add((wantFav and "*  " or "")..label,m.key)
                if m.faction and m.faction~="" and not seen[m.faction] then
                    seen[m.faction]=true
                    factions[#factions+1]=m.faction
                end
            end
        end
    end
    table.sort(factions)
    for _,name in ipairs(factions) do add(UI.tr("ToFaction",name),"f:"..name) end
    if d.frequency then add(UI.tr("Chan_private").."  /  "..(d.frequency/1000).." MHz","private") end
    add(UI.tr("ToAll"),"*")
    add(UI.tr("Chan_sos"),"sos")
    return choices
end

-- Literal search treats brackets and punctuation in callsigns as text.
function UI.filtered(messages, mode, query)
    query = string.lower(query or "")
    local high, normal = {}, {}
    for i=#messages,1,-1 do
        local m=messages[i]
        local channel = m.chan and m.chan~="" and m.chan or "direct"
        local show = mode=="all" or mode==channel or (mode=="unread" and m.new)
            or (mode=="pinned" and m.pinned)
        if show then
            local terms = table.concat({m.sender or "",m.from or "",m.to or "",m.faction or "",
                m.callsign or "",m.text or "",channel,UI.when(m.nextAt or m.d or m.t)}," ")
            if query=="" or string.find(string.lower(terms),query,1,true) then
                local out = (m.pinned or (channel=="sos" and m.new)) and high or normal
                out[#out+1]=m
            end
        end
    end
    for _,m in ipairs(normal) do high[#high+1]=m end
    return high
end

local function fit(label,w)
    local tm=getTextManager()
    if tm:MeasureStringX(small,label)<=w then return label end
    local n=#label
    while n>0 and tm:MeasureStringX(small,label:sub(1,n).."..")>w do n=n-1 end
    return label:sub(1,n)..".."
end

function UI.caption(button,label)
    local title=fit(label,button.width-12)
    button:setTitle(title)
    button.tooltip=title~=label and label or nil
end

function UI.confirm(owner, text, onYes)
    local x,y=getCore():getScreenWidth()/2-230,getCore():getScreenHeight()/2-82
    local modal=ISModalDialog:new(x,y,460,164,text,true,owner,function(window,button)
        if button.internal=="YES" then onYes(window) end
    end,0)
    modal:initialise()
    modal:addToUIManager()
end

-- Brushed housing, inset CRT strip, amber pilot light and a segmented meter.
-- Use native widgets for key bindings, IME input, scrolling and window dragging.
local Shell = ISCollapsableWindow:derive("RMTerminal")
UI.Shell = Shell
function Shell:new(slot,title,width,contentHeight,data)
    local sw,sh=getCore():getScreenWidth(),getCore():getScreenHeight()
    local h=contentHeight + ISCollapsableWindow.TitleBarHeight()
    local o=ISCollapsableWindow.new(self,math.max(0,math.floor((sw-width)/2)),
        math.max(0,math.floor((sh-h)/2)),width,h)
    o.slot=slot
    o.data=data
    o.title=fit(title,width-120)
    o.resizable=false
    o.backgroundColor=rgb(.079,.101,.098)
    o.borderColor=seam
    o.legend={}
    o.lineHeight=math.min(36,math.max(28,getTextManager():getFontHeight(small)+8))
    return o
end

function Shell:show()
    local prev=UI[self.slot]
    if prev then
        self.x=math.max(0,math.min(prev:getX(),getCore():getScreenWidth()-self.width))
        self.y=math.max(0,math.min(prev:getY(),getCore():getScreenHeight()-self.height))
        prev:close()
    end
    UI[self.slot]=self
    self:initialise()
    self:addToUIManager()
    return self
end

function Shell:close()
    self:setVisible(false)
    self:removeFromUIManager()
    if UI[self.slot]==self then UI[self.slot]=nil end
end

function Shell:face(text,status,level)
    self.heading=fit(text,self.width*.55)
    self.indicator=fit(status or "",self.width*.33)
    self.level=level
    return self:titleBarHeight()+69
end

function Shell:prerender()
    ISCollapsableWindow.prerender(self)
    if self.isCollapsed then return end
    local y=self:titleBarHeight()+10
    local w=self.width
    self:drawRect(12,y,w-24,48,1,.013,.041,.032)
    self:drawRectBorder(12,y,w-24,48,1,.28,.37,.31)
    for i=2,45,4 do self:drawRect(14,y+i,w-28,1,.065,.32,.97,.51) end
    self:drawRect(25,y+15,6,6,1,1,.66,.24)
    self:drawText(self.heading or "",42,y+7,mint.r,mint.g,mint.b,1,small)
    self:drawTextRight(self.indicator or "",w-26,y+7,white.r,white.g,white.b,1,small)
    local n=math.floor((w-50)/12)
    local count=math.floor(n*(self.level or 100)/100)
    self:drawRect(25,y+34,n*12-3,4,1,.08,.19,.13)
    if count>0 then self:drawRect(25,y+34,count*12-3,4,1,.39,.83,.51) end
    for i=1,n-1 do self:drawRect(22+i*12,y+34,3,4,1,.013,.041,.032) end
    for _,v in ipairs(self.legend) do
        local c=v.color
        self:drawText(v.text,v.x,v.y,c.r,c.g,c.b,1,small)
    end
end

function Shell:label(x,y,w,text,attention)
    local l={x=x,y=y+5,text=fit(text,w),color=attention and amber or mint}
    self.legend[#self.legend+1]=l
    return l
end

function Shell:key(x,y,w,title,fn,tone)
    local b=ISButton:new(x,y,w,self.lineHeight,"",self,fn)
    b:initialise()
    b:setFont(small)
    b.backgroundColor=tone=="go" and rgb(.10,.28,.18) or rgb(.15,.19,.18)
    b.backgroundColorMouseOver=tone=="danger" and rgb(.43,.19,.09) or rgb(.22,.36,.29)
    b.borderColor=rgb(.32,.41,.36)
    b.textColor=tone=="go" and mint or tone=="danger" and amber or white
    UI.caption(b,title)
    self:addChild(b)
    return b
end

function Shell:entry(x,y,w,h,value,multi,readonly)
    local b=ISTextEntryBox:new(value or "",x,y,w,h)
    b:initialise()
    b:instantiate()
    if multi then b:setMultipleLine(true) end
    if readonly then b:setEditable(false); b:setSelectable(true) end
    b.backgroundColor=screen
    b.borderColor=seam
    b:setTextRGBA(mint.r,mint.g,mint.b,1)
    self:addChild(b)
    return b
end

function Shell:menu(x,y,w,fn)
    local b=ISComboBox:new(x,y,w,self.lineHeight,self,fn)
    b:initialise()
    b.backgroundColor=panel
    b.textColor=white
    b.borderColor=seam
    self:addChild(b)
    return b
end

function Shell:list(x,y,w,h,fn)
    local b=ISScrollingListBox:new(x,y,w,h)
    b:initialise()
    b:instantiate()
    b:setFont("Small",5)
    b.drawBorder=true
    b.backgroundColor=screen
    b.borderColor=seam
    b.selectionColor=selected
    b.textColor=mint
    b.selectedTextColor=white
    if fn then b:setOnMouseDownFunction(self,fn) end
    self:addChild(b)
    return b
end
