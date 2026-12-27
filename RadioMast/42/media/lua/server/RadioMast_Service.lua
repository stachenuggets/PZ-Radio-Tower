require "RadioMast_Equipment"
local RM = RadioMast
local prefix = "IGUI_RadioMast_"
local fields = {"antenna","transmitter","cabinet","battery"}
local modules = {"battery","amplifier","armor","economizer"}
local function clamp(n,hi)
    return math.max(0,math.min(hi,n))
end

-- Upgrade in place. Keep existing IDs, coordinates, pad snapshots, faction, owner,
-- queues, time stamps and unknown fields. Never seed a second mailbox on reload.
function RM.upgradeRecord(m, box)
    if (m.rmSchema or 0)>=2 then return end
    local c = clamp(tonumber(m.cond) or 100,100)
    m.parts = m.parts or {}
    for _,part in ipairs(fields) do
        if m.parts[part]==nil then m.parts[part]=part=="battery" and 100 or c end
    end
    m.upgrades = m.upgrades or {}
    m.chargeWh = m.chargeWh or 0
    m.cond = math.min(c,m.parts.antenna,m.parts.transmitter,m.parts.cabinet)
    m.style = RM.validStyle(m.style) and m.style or "civilian"
    m.seq = m.seq or 0
    if box then
        local unread=0
        for _,msg in ipairs(box) do
            m.seq=math.max(m.seq,tonumber(msg.id) or 0)
            if msg.read and not msg.readBy then msg.legacyRead=true end
            if msg.d and not msg.read then unread=unread+1 end
        end
        m.unread=unread
    end
    m.rmSchema=2
end

local function sync(m)
    m.cond=math.min(m.parts.antenna,m.parts.transmitter,m.parts.cabinet)
end

local function capacity(m)
    if not m.upgrades.battery then return 0 end
    return RM.opt("BackupWh") * m.parts.battery/100
end

function RM.noteTransmission(m)
    m.txUntil=getGameTime():getWorldAgeHours()+1/60
end

function RM.powerSource(obj,sq,m)
    if m and (m.cond or 100)<=0 then return "broken" end
    if not RM.opt("RequirePower") then return "grid" end
    if SandboxVars.ElecShutModifier > -1 and getGameTime():getWorldAgeHours()/24
        + (getSandboxOptions():getTimeSinceApo()-1)*30 < SandboxVars.ElecShutModifier then
        return "grid"
    end
    if sq:haveElectricity() or (LiveWire and LiveWire.API and LiveWire.API.consumerPowered
        and LiveWire.API.consumerPowered(obj)==true) then return "line" end
    if m and m.upgrades and capacity(m)>0 and m.chargeWh>0 then return "battery" end
    return "outage"
end

function RM.operating(source)
    return source=="grid" or source=="line" or source=="battery"
end

-- Charge and wear only once per simulated minute. Read-only service queries
-- and a refresh after an upgrade must never advance the clock.
function RM.advanceMinute(m,source,now)
    if not RM.operating(source) then return end
    local cap=capacity(m)
    local days=RM.opt("WearDays")
    local tx=(m.txUntil or 0)>=now and (m.txUntil or 0)>0
    if source=="battery" then
        -- The pulse can finish exactly on the next minute boundary.
        local load=RM.loadWatts(m,tx and now-0.000001 or now)
        m.chargeWh=math.max(0, math.min(cap,m.chargeWh)-load/60)
        if m.chargeWh<0.000001 then m.chargeWh=0 end
    elseif cap>0 then
        m.chargeWh=math.min(cap,m.chargeWh+RM.opt("ChargeWatts")/60)
    end
    if days>0 then
        local amount=100/(days*1440)*(m.upgrades.armor and .65 or 1)
        local p=m.parts
        p.antenna=math.max(0,p.antenna-amount*.84)
        p.transmitter=math.max(0,p.transmitter-amount*(tx and 1.5 or 1))
        p.cabinet=math.max(0,p.cabinet-amount*.6)
        if source=="battery" then
            p.battery=math.max(0,p.battery-amount*2)
            m.chargeWh=math.min(m.chargeWh,capacity(m))
        end
        sync(m)
    end
end

function RM.radius(m)
    return RM.opt("Radius")*(m.upgrades and m.upgrades.amplifier and 1.5 or 1)
end

function RM.signal(m,distance,storm)
    if not m.on or distance>RM.radius(m) then return 0 end
    local strength = 100 - 55*distance/RM.radius(m) - (100-(m.cond or 100))*.35
    -- Reserve zero for outside coverage. Storm static never loses the text.
    return math.max(1,clamp(math.floor(strength-(storm and 25 or 0)+.5),100))
end

local function material(name,n)
    return {item="Base."..name,count=n}
end
local upgrades = {
    battery={level=2,items={material("CarBattery1",1),material("ElectricWire",2)}},
    amplifier={level=4,items={material("RadioTransmitter",1),material("ElectronicsScrap",3)}},
    armor={level=2,items={material("SheetMetal",2),material("ScrapMetal",3)}},
    economizer={level=3,items={material("ElectronicsScrap",3),material("ElectricWire",2)}}
}

local function repairCost(condition,level)
    local n=1+math.floor((100-condition)/35)
    if level>=6 then n=math.max(1,n-1) end
    return {level=2,items={material("ElectronicsScrap",n),material("ElectricWire",1)},
            gain=math.min(100-condition,20+level*2.5)}
end

-- Inventory can include bags inside bags. Plan the entire transaction before
-- removing anything. A missing last wire must never consume the first part.
local function stock(player)
    local byType={}
    local function visit(inv)
        local list=inv:getItems()
        for i=0,list:size()-1 do
            local it=list:get(i)
            if instanceof(it,"InventoryContainer") then
                visit(it:getInventory())
            elseif not it.isBroken or not it:isBroken() then
                local name=it:getFullType()
                local bucket=byType[name] or {}
                bucket[#bucket+1]=it
                byType[name]=bucket
                if name=="Base.Screwdriver" or (ItemTag and ItemTag.SCREWDRIVER and it.hasTag and it:hasTag(ItemTag.SCREWDRIVER)) then
                    byType.tool=true
                end
            end
        end
    end
    visit(player:getInventory())
    return byType
end

local function plan(inv,level,cost)
    if level<cost.level then return nil,prefix.."Problem_NeedSkill",cost.level end
    if not inv.tool then return nil,prefix.."Problem_NeedScrewdriver" end
    local items={}
    for _,entry in ipairs(cost.items) do
        local group=inv[entry.item] or {}
        if #group<entry.count then return nil,prefix.."ServiceMaterials" end
        for i=1,entry.count do items[#items+1]=group[i] end
    end
    return items
end

local function worst(m)
    local part="antenna"
    for _,id in ipairs(fields) do
        if (id~="battery" or m.upgrades.battery) and m.parts[id]<m.parts[part] then part=id end
    end
    return part
end

function RM.serviceData(m,player)
    local sq=getCell():getGridSquare(m.x,m.y,m.z)
    local source=RM.powerSource(RM.Core.findMast(sq),sq,m)
    local now=RM.Core.now()
    local level=player:getPerkLevel(Perks.Electricity)
    local inv=stock(player)
    local cap=capacity(m)
    local watts=RM.loadWatts(m,now)
    local d={name=m.name, key=RM.Core.key(m.x,m.y,m.z),style=m.style,power=source,
        watts=watts,transmitting=(m.txUntil or 0)>now,cond=math.floor(m.cond),
        charge=cap>0 and math.floor(clamp(100*m.chargeWh/cap,100)) or 0,
        hours=watts>0 and math.floor(10*math.min(cap,m.chargeWh)/watts)/10 or 0,parts={},upgrades={}}
    local reason=source
    if source=="broken" then reason=worst(m)
    elseif source=="outage" and m.upgrades.battery then reason=cap>0 and "empty" or "battery"
    elseif m.cond<=25 then reason=worst(m) end
    d.diagnosis=prefix.."Diag_"..reason
    for _,id in ipairs(fields) do
        local c=m.parts[id]
        local installed=id~="battery" or m.upgrades.battery==true
        local cost=repairCost(c,level)
        d.parts[#d.parts+1]={id=id,cond=math.floor(c),installed=installed,cost=cost,
            ready=installed and c<99.5 and plan(inv,level,cost)~=nil}
    end
    for _,id in ipairs(modules) do
        d.upgrades[#d.upgrades+1]={id=id,installed=m.upgrades[id]==true,cost=upgrades[id],
            ready=not m.upgrades[id] and plan(inv,level,upgrades[id])~=nil}
    end
    return d
end

function RM.serviceCommand(player,m,cmd,args)
    local id=args.part
    if cmd=="style" then
        if not RM.validStyle(args.style) then return false,prefix.."ServiceInvalid" end
        m.style=args.style
    else
        local level=player:getPerkLevel(Perks.Electricity)
        local cost
        if cmd=="repair" then
            id=id or worst(m)
            if not m.parts[id] or (id=="battery" and not m.upgrades.battery) then return false,prefix.."ServiceInvalid" end
            if m.parts[id]>=99.5 then return false,prefix.."Problem_FullCondition" end
            cost=repairCost(m.parts[id],level)
        elseif cmd=="install" and upgrades[id] and not m.upgrades[id] then
            cost=upgrades[id]
        else return false,prefix.."ServiceInvalid" end
        local items,err,needed=plan(stock(player),level,cost)
        if not items then return false,err,needed end
        local initial
        if cmd=="install" and id=="battery" then initial=clamp(items[1]:getCurrentUsesFloat(),1) end
        for _,it in ipairs(items) do
            local container=it:getContainer()
            container:Remove(it)
            sendRemoveItemFromContainer(container,it)
        end
        if cmd=="install" then
            m.upgrades[id]=true
            if id=="battery" then m.chargeWh=capacity(m)*initial end
        else
            m.parts[id]=math.min(100,m.parts[id]+cost.gain)
            sync(m)
        end
        pcall(addXp,player,Perks.Electricity,4)
    end
    RM.Core.updateTower(m)
    return true,prefix.."ServiceDone"
end
