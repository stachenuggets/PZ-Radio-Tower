require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISTextEntryBox"
require "ISUI/ISScrollingListBox"
require "ISUI/ISTextBox"
require "ISUI/ISModalDialog"
require "ISUI/ISLabel"
require "RadioMast_Config"
require "RadioMast_Tuning"

-- Tower windows: the inbox (read, reply, delete, rename), the compose window, and the admin
-- window. All data comes from the server (RadioMast_Mail.lua); nothing is trusted from here.
-- Every string goes through getText, so the mod is translated (Translate/<LANG>/*.json).

RadioMastUI = RadioMastUI or {}

local T = getText

local function say(text)
    local p = getPlayer()
    if p then p:Say(text) end
end

local function when(hours)
    local day = math.floor(hours / 24) + 1
    local h = math.floor(hours % 24)
    local m = math.floor((hours * 60) % 60)
    return T("IGUI_RadioMast_DayTime", day, string.format("%02d", h), string.format("%02d", m))
end

local function tagged(name, faction)
    return name .. (faction ~= "" and ("  [" .. faction .. "]") or "")
end

local function isStaff()
    if getDebug() then return true end
    local lvl = getAccessLevel and getAccessLevel()
    return lvl ~= nil and lvl ~= "" and string.lower(lvl) ~= "none"
end

-- ---------------------------------------------------------------- compose

RMCompose = ISCollapsableWindow:derive("RMCompose")

function RMCompose:new(x, y, data, toKey)
    local o = ISCollapsableWindow.new(self, x, y, 440, 300)
    o.title = T("IGUI_RadioMast_NewMessage")
    o.resizable = false
    o.data = data
    o.toKey = toKey
    return o
end

function RMCompose:createChildren()
    ISCollapsableWindow.createChildren(self)
    local top = self:titleBarHeight() + 8

    self.toLabel = ISLabel:new(10, top + 4, 20, T("IGUI_RadioMast_To"), 1, 1, 1, 1, UIFont.Small, true)
    self.toLabel:initialise()
    self:addChild(self.toLabel)

    self.combo = ISComboBox:new(50, top, 380, 24, nil, nil)
    self.combo:initialise()
    self:addChild(self.combo)

    local others, factions, seen = {}, {}, {}
    for _, m in ipairs(self.data.masts) do
        if m.key ~= self.data.key then others[#others + 1] = m end
        if m.faction ~= "" and not seen[m.faction] then
            seen[m.faction] = true
            factions[#factions + 1] = m.faction
        end
    end
    if #others > 0 then
        self.combo:addOptionWithData(T("IGUI_RadioMast_ToAll"), "*")
        table.sort(factions)
        for _, f in ipairs(factions) do
            self.combo:addOptionWithData(T("IGUI_RadioMast_ToFaction", f), "f:" .. f)
        end
    end
    for _, m in ipairs(others) do
        local label = tagged(m.name, m.faction)
        if not m.on then label = label .. " " .. T("IGUI_RadioMast_Offline") end
        self.combo:addOptionWithData(label, m.key)
    end
    if self.toKey then self.combo:setSelectedData(self.toKey) end

    self.text = ISTextEntryBox:new("", 10, top + 36, 420, 150)
    self.text:initialise()
    self.text:instantiate()
    self.text:setMultipleLine(true)
    self.text:setMaxLines(12)
    self:addChild(self.text)

    self.send = ISButton:new(10, top + 196, 100, 26, T("IGUI_RadioMast_Send"), self, RMCompose.onSend)
    self.send:initialise()
    self:addChild(self.send)
    self.cancel = ISButton:new(120, top + 196, 100, 26, T("IGUI_RadioMast_Cancel"), self, RMCompose.close)
    self.cancel:initialise()
    self:addChild(self.cancel)
end

function RMCompose:onSend()
    local to = self.combo:getSelectedData()
    if not to then say(T("IGUI_RadioMast_NoOther")) return end
    local body = self.text:getText()
    if not body or body:match("^%s*$") then say(T("IGUI_RadioMast_WriteFirst")) return end
    sendClientCommand(getPlayer(), "RadioMast", "send", { from = self.data.key, to = to, text = body })
end

function RMCompose:close()
    self:setVisible(false)
    self:removeFromUIManager()
    if RadioMastUI.compose == self then RadioMastUI.compose = nil end
end

-- ---------------------------------------------------------------- inbox

RMInbox = ISCollapsableWindow:derive("RMInbox")

function RMInbox:new(x, y, data)
    local o = ISCollapsableWindow.new(self, x, y, 520, 460)
    o.title = tagged(data.name, data.faction)
    o.resizable = false
    o.data = data
    return o
end

function RMInbox:createChildren()
    ISCollapsableWindow.createChildren(self)
    local top = self:titleBarHeight() + 8
    local d = self.data

    if d.wears then
        local worn = d.cond < 25
        self.condLabel = ISLabel:new(10, top, 20, T("IGUI_RadioMast_Condition", d.cond .. "%"),
            worn and 1 or 0.8, worn and 0.4 or 0.9, worn and 0.35 or 0.8, 1, UIFont.Small, true)
        self.condLabel:initialise()
        self:addChild(self.condLabel)
        top = top + 22
    end

    if not d.canRead then
        self.note = ISLabel:new(10, top, 20, T("IGUI_RadioMast_Private"), 1, 1, 1, 1, UIFont.Small, true)
        self.note:initialise()
        self:addChild(self.note)
    else
        self.list = ISScrollingListBox:new(10, top, 500, 170)
        self.list:initialise()
        self.list:instantiate()
        self.list.itemheight = 22
        self.list.font = UIFont.Small
        self.list.drawBorder = true
        self.list.target = self
        self.list.onmousedown = RMInbox.onPick
        self:addChild(self.list)
        for i = #d.messages, 1, -1 do                        -- newest first
            local m = d.messages[i]
            local chan = m.chan ~= "" and ("(" .. T("IGUI_RadioMast_Chan_" .. m.chan) .. ") ") or ""
            self.list:addItem((m.new and "* " or "") .. when(m.d or m.t) .. "   " .. chan .. tagged(m.from, m.faction), m)
        end

        self.body = ISTextEntryBox:new("", 10, top + 180, 500, 160)
        self.body:initialise()
        self.body:instantiate()
        self.body:setMultipleLine(true)
        self.body:setEditable(false)
        self:addChild(self.body)
        if #d.messages == 0 then self.body:setText(T("IGUI_RadioMast_NoMessages")) end
    end

    local y = top + 350
    local function btn(x, w, title, fn)
        local b = ISButton:new(x, y, w, 26, title, self, fn)
        b:initialise()
        self:addChild(b)
        return b
    end
    btn(10, 110, T("IGUI_RadioMast_NewMessage"), RMInbox.onCompose)
    if d.canRead then
        btn(130, 80, T("IGUI_RadioMast_Reply"), RMInbox.onReply)
        btn(220, 80, T("IGUI_RadioMast_Delete"), RMInbox.onDelete)
        btn(310, 80, T("IGUI_RadioMast_Rename"), RMInbox.onRename)
    end
    btn(430, 80, T("IGUI_RadioMast_Close"), RMInbox.close)
end

function RMInbox:onPick(msg)
    if not msg then return end
    self.picked = msg
    local delayed = msg.d and msg.t and (msg.d - msg.t) > 0.05
    self.body:setText(msg.text .. "\n\n-- " .. msg.sender .. ", " .. msg.from
        .. "\n" .. T("IGUI_RadioMast_SentAt", when(msg.t))
        .. (delayed and ("   " .. T("IGUI_RadioMast_DeliveredAt", when(msg.d))) or ""))
end

function RMInbox:onCompose()
    RadioMastUI.openCompose(self.data, nil)
end

function RMInbox:onReply()
    if self.picked then RadioMastUI.openCompose(self.data, self.picked.fromKey) else say(T("IGUI_RadioMast_PickFirst")) end
end

function RMInbox:onDelete()
    if not self.picked then say(T("IGUI_RadioMast_PickFirst")) return end
    sendClientCommand(getPlayer(), "RadioMast", "delete", { key = self.data.key, id = self.picked.id })
end

function RMInbox:onRename()
    local modal = ISTextBox:new(self:getX() + 40, self:getY() + 60, 320, 120, T("IGUI_RadioMast_RenamePrompt"),
        self.data.name, self, RMInbox.onRenameDone)
    modal:initialise()
    modal:addToUIManager()
end

function RMInbox:onRenameDone(button)
    if button.internal == "OK" then
        sendClientCommand(getPlayer(), "RadioMast", "rename", { key = self.data.key, name = button.parent.entry:getText() })
    end
end

function RMInbox:close()
    self:setVisible(false)
    self:removeFromUIManager()
    if RadioMastUI.inbox == self then RadioMastUI.inbox = nil end
end

-- ---------------------------------------------------------------- admin

RMAdmin = ISCollapsableWindow:derive("RMAdmin")

function RMAdmin:new(x, y, towers)
    local o = ISCollapsableWindow.new(self, x, y, 760, 470)
    o.title = T("IGUI_RadioMast_AdminTitle")
    o.resizable = false
    o.towers = towers
    return o
end

function RMAdmin:createChildren()
    ISCollapsableWindow.createChildren(self)
    local top = self:titleBarHeight() + 8
    self.list = ISScrollingListBox:new(10, top, 740, 320)
    self.list:initialise()
    self.list:instantiate()
    self.list.itemheight = 22
    self.list.font = UIFont.Small
    self.list.drawBorder = true
    self:addChild(self.list)
    self:fill(self.towers)

    local y = top + 332
    local function btn(x, yy, w, title, fn)
        local b = ISButton:new(x, yy, w, 26, title, self, fn)
        b:initialise()
        self:addChild(b)
    end
    btn(10, y, 100, T("IGUI_RadioMast_AdminRefresh"), RMAdmin.onRefresh)
    btn(120, y, 110, T("IGUI_RadioMast_AdminTeleport"), RMAdmin.onTeleport)
    btn(240, y, 110, T("IGUI_RadioMast_AdminWipe"), RMAdmin.onWipe)
    btn(360, y, 130, T("IGUI_RadioMast_AdminRemove"), RMAdmin.onRemove)
    btn(670, y, 80, T("IGUI_RadioMast_Close"), RMAdmin.close)
    btn(10, y + 34, 180, T("IGUI_RadioMast_AdminPurge"), RMAdmin.onPurge)
    btn(200, y + 34, 200, T("IGUI_RadioMast_AdminSweep"), RMAdmin.onSweep)
end

function RMAdmin:fill(towers)
    self.towers = towers
    self.list:clear()
    for _, t in ipairs(towers) do
        local row = tagged(t.name, t.faction) .. "   (" .. t.x .. ", " .. t.y .. ")   " .. t.owner .. "   "
            .. T(t.on and "IGUI_RadioMast_AdminOn" or "IGUI_RadioMast_AdminOff") .. "   "
            .. T("IGUI_RadioMast_AdminStats", t.unread, t.count, t.cond .. "%")
        if t.gone then row = row .. "   (" .. T("IGUI_RadioMast_AdminGone") .. ")" end
        self.list:addItem(row, t)
    end
end

function RMAdmin:selected()
    local item = self.list.items[self.list.selected]
    return item and item.item
end

function RMAdmin:ask(cmd)
    local t = self:selected()
    if t then sendClientCommand(getPlayer(), "RadioMast", cmd, { id = t.id }) end
end

function RMAdmin:onRefresh() sendClientCommand(getPlayer(), "RadioMast", "admin_list", { refresh = true }) end
function RMAdmin:onWipe() self:ask("admin_wipe") end

function RMAdmin:onTeleport()
    local t = self:selected()
    if not t then return end
    local x, y, z = t.x + 1, t.y + 1, t.z
    if isClient() then
        SendCommandToServer("/teleportto " .. x .. "," .. y .. "," .. z)
    else
        local p = getPlayer()
        p:setX(x + 0.5); p:setY(y + 0.5); p:setZ(z)
        p:setLastX(x + 0.5); p:setLastY(y + 0.5)
    end
end

local function isUnnamed(t)
    return t.name == nil or t.name == "" or string.sub(t.name, 1, 7) == "Unnamed"
end

function RMAdmin:onPurge()
    local n = 0
    for _, t in ipairs(self.towers) do if isUnnamed(t) then n = n + 1 end end
    if n == 0 then say(T("IGUI_RadioMast_AdminNothingToPurge")) return end
    local modal = ISModalDialog:new(getCore():getScreenWidth() / 2 - 175, getCore():getScreenHeight() / 2 - 75, 350, 150,
        T("IGUI_RadioMast_AdminConfirmPurge", n), true, self, RMAdmin.onPurgeConfirmed, 0)
    modal:initialise()
    modal:addToUIManager()
end

function RMAdmin:onPurgeConfirmed(button)
    if button.internal == "YES" then sendClientCommand(getPlayer(), "RadioMast", "admin_purge", { all = true }) end
end

function RMAdmin:onSweep()
    sendClientCommand(getPlayer(), "RadioMast", "admin_sweep", { near = true })
end

function RMAdmin:onRemove()
    local t = self:selected()
    if not t then return end
    local modal = ISModalDialog:new(getCore():getScreenWidth() / 2 - 175, getCore():getScreenHeight() / 2 - 75, 350, 150,
        T("IGUI_RadioMast_AdminConfirmRemove", t.name), true, self, RMAdmin.onRemoveConfirmed, 0)
    modal:initialise()
    modal:addToUIManager()
    self.pendingRemove = t
end

function RMAdmin:onRemoveConfirmed(button)
    if button.internal == "YES" and self.pendingRemove then
        sendClientCommand(getPlayer(), "RadioMast", "admin_remove", { id = self.pendingRemove.id })
    end
    self.pendingRemove = nil
end

function RMAdmin:close()
    self:setVisible(false)
    self:removeFromUIManager()
    if RadioMastUI.admin == self then RadioMastUI.admin = nil end
end

-- ---------------------------------------------------------------- plumbing

function RadioMastUI.openCompose(data, toKey)
    if RadioMastUI.compose then RadioMastUI.compose:close() end
    local w = RMCompose:new(getCore():getScreenWidth() / 2 - 100, getCore():getScreenHeight() / 2 - 120, data, toKey)
    w:initialise()
    w:addToUIManager()
    RadioMastUI.compose = w
end

function RadioMastUI.showInbox(data)
    local x, y = getCore():getScreenWidth() / 2 - 260, getCore():getScreenHeight() / 2 - 230
    if RadioMastUI.inbox then
        x, y = RadioMastUI.inbox:getX(), RadioMastUI.inbox:getY()
        RadioMastUI.inbox:close()
    end
    local w = RMInbox:new(x, y, data)
    w:initialise()
    w:addToUIManager()
    RadioMastUI.inbox = w
end

function RadioMastUI.showAdmin(towers)
    if RadioMastUI.admin then
        RadioMastUI.admin:fill(towers)
        return
    end
    local w = RMAdmin:new(getCore():getScreenWidth() / 2 - 320, getCore():getScreenHeight() / 2 - 210, towers)
    w:initialise()
    w:addToUIManager()
    RadioMastUI.admin = w
end

-- the chime when mail arrives (defined in media/scripts/radiomast_sounds.txt)
function RadioMastUI.chime()
    local p = getPlayer()
    if p then pcall(function() p:getEmitter():playSound("RadioMastAlert") end) end
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= "RadioMast" then return end
    if command == "inbox" then
        RadioMastUI.showInbox(args)
        if RadioMastUI.compose then RadioMastUI.compose.data = args end
    elseif command == "sent" then
        if args.queued and args.queued > 0 then
            if args.count > 1 then
                say(T("IGUI_RadioMast_SentQueuedMany", args.count, args.queued))
            else
                say(T("IGUI_RadioMast_SentQueued", args.to))
            end
        elseif args.count > 1 then
            say(T("IGUI_RadioMast_SentMany", args.count))
        else
            say(T("IGUI_RadioMast_Sent", args.to))
        end
        if RadioMastUI.compose then RadioMastUI.compose:close() end
    elseif command == "alert" then
        RadioMastUI.chime()
        local p = getPlayer()
        if p then pcall(p.setHaloNote, p, T("IGUI_RadioMast_Alert", args.name), 255, 90, 80, 300) end
    elseif command == "net" then
        -- general-channel chatter, heard on a radio tuned to the network frequency
        local p = args.playerNum and getSpecificPlayer(args.playerNum) or getPlayer()
        if not p or not RadioMast.receiveBroadcast(p, args.storm == true) then return end
        local line = T("IGUI_RadioMast_NetLine", args.tower, args.who, args.text)
        if p and not pcall(p.addLineChatElement, p, line, 0.55, 0.85, 1.0) then p:Say(line) end
    elseif command == "adminlist" then
        RadioMastUI.showAdmin(args.towers)
    elseif command == "info" or command == "problem" then
        say(T(args.k, args.a1, args.a2))
    end
end)

-- ---------------------------------------------------------------- right-click entries

-- sprite of any piece -> where the tower's mast square is relative to it
local OFFSET = {}
for _, name in ipairs(RadioMast.SPRITE_LIST) do OFFSET[name] = { 0, 0, 0 } end
for _, p in ipairs(RadioMast.PIECES) do
    local offset = { p[1], p[2], p[3] }
    OFFSET[p[4]] = offset
    local lit = RadioMast.BEACON_LIT and RadioMast.BEACON_LIT[p[4]]
    if lit then OFFSET[lit] = offset end
end

local function mastKeyOf(obj)
    local spr = obj:getSprite()
    local off = spr and OFFSET[spr:getName()]
    local sq = obj:getSquare()
    if not off or not sq then return nil end
    return (sq:getX() - off[1]) .. "," .. (sq:getY() - off[2]) .. "," .. (sq:getZ() - off[3])
end

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldObjects, test)
    if test then return end
    for _, obj in ipairs(worldObjects) do
        local key = mastKeyOf(obj)
        if key then
            local player = getSpecificPlayer(playerNum)
            context:addOption(T("ContextMenu_RadioMast_Messages"), player, function(p)
                sendClientCommand(p, "RadioMast", "open", { key = key })
            end)
            if RadioMast.opt("WearDays") > 0 then
                context:addOption(T("ContextMenu_RadioMast_Repair"), player, function(p)
                    ISTimedActionQueue.add(ISRepairRadioTower:new(p, key))
                end)
            end
            if isStaff() then
                context:addOption(T("ContextMenu_RadioMast_Admin"), player, function(p)
                    sendClientCommand(p, "RadioMast", "admin_list", { refresh = true })
                end)
            end
            return
        end
    end
end)
