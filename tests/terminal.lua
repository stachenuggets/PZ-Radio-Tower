-- Headless tests for the real terminal controllers, with lightweight controls.
-- Run from the repository root using lua tests/terminal.lua.
local lua="RadioMast/42/media/lua/"
package.path=lua.."shared/?.lua;"..lua.."client/?.lua;"..package.path
for _,name in ipairs({"ISCollapsableWindow","ISButton","ISComboBox","ISTextEntryBox",
        "ISScrollingListBox","ISTextBox","ISModalDialog"}) do package.loaded["ISUI/"..name]=true end
package.loaded.RadioMast_Tuning=true
local function noop() end
local player={data={},getModData=function(p) return p.data end,Say=noop}
function getPlayer() return player end
local command,args,respond
function sendClientCommand(p,mod,cmd,a)
    assert(p==player and mod=="RadioMast")
    command,args=cmd,a
end
Events={OnServerCommand={Add=function(fn) respond=fn end}, OnFillWorldObjectContextMenu={Add=noop}}
function getCore() return {getScreenWidth=function() return 1280 end,getScreenHeight=function() return 720 end} end
function getTextManager() return {MeasureStringX=function(_,f,s) return #s*7 end,getFontHeight=function() return 16 end} end
function getText(k,a,b,c) return k.." "..tostring(a or "") end
UIFont={Small="Small"}

local Widget={}
function Widget:derive(name)
    self.__index=self
    return setmetatable({kind=name},self)
end
function Widget:new(x,y,w,h,title,target,callback)
    self.__index=self
    return setmetatable({x=x,y=y,width=w,height=h,title=title,target=target,callback=callback,
        options={},selected=0,items={},children={}},self)
end
for _,name in ipairs({"initialise","instantiate","setVisible","removeFromUIManager","setYScroll",
    "setFont","setClearButton","setMultipleLine","setMaxLines","setMaxTextLength","setOnlyNumbers",
    "setSelectable","setTextRGBA","prerender","createChildren","drawRect","drawRectBorder",
    "drawText","drawTextRight"}) do Widget[name]=noop end
function Widget:addToUIManager() self:createChildren() end
function Widget:getX() return self.x end
function Widget:getY() return self.y end
function Widget:TitleBarHeight() return 20 end
Widget.titleBarHeight=Widget.TitleBarHeight
function Widget:addChild(c)
    assert(c.x>=0 and c.y>=0 and c.x+c.width<=self.width and c.y+c.height<=self.height,c.kind.." outside window")
    for _,other in ipairs(self.children) do
        assert(c.x+c.width<=other.x or other.x+other.width<=c.x or
            c.y+c.height<=other.y or other.y+other.height<=c.y,c.kind.." overlaps "..other.kind)
    end
    self.children[#self.children+1]=c
end
function Widget:setTitle(s) self.title=s end
function Widget:setPlaceholderText(s) self.placeholder=s end
function Widget:getText() return self.title end
Widget.setText=Widget.setTitle
function Widget:setEnable(b) self.enabled=b end
Widget.setEnabled=Widget.setEnable
Widget.setEditable=Widget.setEnable
function Widget:setSelected(i) self.selected=i end
function Widget:setSelectedData(key)
    for i,o in ipairs(self.options) do if o.data==key then self.selected=i end end
end
function Widget:getSelectedData() return self.options[self.selected].data end
function Widget:addOptionWithData(s,d)
    self.options[#self.options+1]={text=s,data=d}
    if self.selected==0 then self.selected=1 end
end
function Widget:clear() self.options={}; self.items={} end
function Widget:addItem(s,d) self.items[#self.items+1]={text=s,item=d} end
function Widget:setOnMouseDownFunction(w,f) self.target=w; self.pick=f end
ISCollapsableWindow=Widget:derive("window")
ISTextEntryBox=Widget:derive("entry")
function ISTextEntryBox:new(s,x,y,w,h) return Widget.new(self,x,y,w,h,s) end
ISButton=Widget:derive("button")
ISScrollingListBox=Widget:derive("list")
ISComboBox=Widget:derive("combo")
function ISComboBox:new(x,y,w,h,target,fn) return Widget.new(self,x,y,w,h,nil,target,fn) end
ISModalDialog=Widget:derive("modal")
local confirm
function ISModalDialog:new(x,y,w,h,text,yn,target,callback)
    confirm=function(choice) callback(target,{internal=choice}) end
    return Widget.new(self,x,y,w,h,text)
end

require "RadioMast_UI"
local UI=RadioMastUI
for _,part in ipairs(RadioMast.PIECES) do
    local square={getX=function() return 12+part[1] end,getY=function() return 22+part[2] end,
        getZ=function() return part[3] end}
    local obj={getSquare=function() return square end,getSprite=function(o) return o end,
        getName=function(o) return o.name end}
    for _,style in ipairs(RadioMast.styles) do
        for _,cond in ipairs({100,75,50,25,0}) do
            obj.name=RadioMast.pieceSprite(part[4],style,cond)
            assert(UI.mastKey(obj)=="12,22,0","variant must open its own cabinet")
        end
    end
end
local rights={read=true,send=true,manage=true,grant=true,schedule=true,service=true,rename=true}
local d={key="base",name="West Point",callsign="KNOX-03",faction="Rescue",frequency=128500,
    permissions=rights,canRead=true,cond=84,roles={Alex="reader"},masts={
        {key="base",name="West Point",faction="Rescue",on=true},
        {key="other",name="Mill",faction="Rescue",on=true},
        {key="test",name="Warehouse",faction="",on=false}},
    messages={{id=1,t=26,d=28,from="Mill",fromKey="other",sender="Alex",faction="Rescue",
        pinned=true,text="Meet at [gate].",new=true,chan=""},{id=2,t=30,d=30,from="Warehouse",
        fromKey="test",sender="Jules",text="Supply call",new=true,chan="sos"}},
    sent={{id=1,t=25,to="Rescue",chan="private",delivered=1,queued=2,failed=0,text="Check in."}},
    schedules={{id=2,to="Mill",nextAt=49,interval=3,text="Radio check"}}}
respond("RadioMast","inbox",d)
local inbox=UI.inbox
inbox:prerender()
assert(command==nil and #inbox.listBox.items==2)
assert(#UI.filtered(d.messages,"pinned","[gate]")==1)
assert(#UI.filtered(d.messages,"sos","jUlEs")==1)
assert(#UI.filtered(d.messages,"all","rescue")==1)
inbox.listBox.selected=1
inbox:pick(d.messages[2])
assert(command=="read" and args.id==2 and #UI.filtered(d.messages,"unread","")==1)
inbox:onPin()
assert(command=="pin" and args.id==2)
inbox.folders:setSelectedData("sent")
inbox:changeFolder()
inbox:pick(d.sent[1])
assert(not inbox.reply.enabled and not inbox.delete.enabled)
inbox.folders:setSelectedData("schedules")
inbox:changeFolder()
inbox:pick(d.schedules[1])
inbox:onDelete()
confirm("YES")
assert(command=="cancel_schedule" and args.id==2)
inbox:onAccess()
UI.settings:pick("Alex")
UI.settings:changeRole()
confirm("YES")
assert(command=="role" and args.role=="reader" and args.username=="Alex")
UI.settings:changeFrequency()
assert(command=="frequency" and args.frequency==128500)
UI.openCompose(d,"test")
local box=UI.compose
box:toggleFavorite()
assert(box.combo.options[2].data=="test")
box.text:setText("secret dispatch")
box.combo:setSelectedData("*")
box:switch()
assert(box.text:getText()=="")
box:close()
UI.openCompose(d,"missing")
assert(UI.compose.to=="" and not UI.compose.text.enabled)
UI.openCompose(d,"test")
assert(UI.compose.text:getText()=="secret dispatch")
UI.compose:send()
assert(command=="send" and args.to=="test" and args.text=="secret dispatch")
respond("RadioMast","sent",{count=1,to="Warehouse",queued=1})
assert(not UI.compose and UI.draft(UI.preferences(player),"base","test")=="")
UI.openCompose(d,"sos")
assert(not UI.compose.repeatMenu.enabled)
UI.compose.text:setText("Help")
UI.compose:send()
confirm("NO")
assert(args.to=="test")
UI.compose:close()
local t={id="base",name="Unnamed tower",faction="",owner="Alex",x=1,y=2,z=0,unread=0,count=1,cond=100}
respond("RadioMast","adminlist",{towers={t},audit={{actor="Alex",action="role",count=1,t=18}}})
UI.admin:preview()
assert(command=="admin_preview")
respond("RadioMast","adminpreview",{towers={t},token="test-token"})
UI.admin:confirmPurge()
confirm("YES")
assert(command=="admin_purge" and args.token=="test-token")
RadioMast.costText=function() return "parts" end
local service={name="Test",cond=50,watts=220,charge=24,hours=1,style="military",diagnosis="Test",
    power="battery",canService=true,canManage=false,key="1,2,0",parts={},upgrades={}}
for i=1,4 do
    service.parts[i]={id="test",installed=true,cond=50,ready=true}
    service.upgrades[i]={id="test",installed=false,ready=true}
end
respond("RadioMast","service",service)
assert(UI.service.children[1].enabled and not UI.service.children[5].enabled)
respond("RadioMast","inbox",{permissions={read=false,send=false},key="private",name="Private",cond=100})
assert(not UI.inbox.listBox and not UI.inbox.children[1].enabled)
print("PASS: station windows, search, read, pin, sent, schedule, roles, drafts, favorites, service and purge preview")
