require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISTextEntryBox"
require "ISUI/ISScrollingListBox"
require "ISUI/ISTextBox"
require "ISUI/ISLabel"
require "RadioMast_Config"

-- Mast messaging windows: an inbox (read, reply, delete, rename) and a compose window.
-- All data comes from the server (RadioMast_Mail.lua); nothing is trusted from here.

RadioMastUI = RadioMastUI or {}

local function say(text)
    local p = getPlayer()
    if p then p:Say(text) end
end

local function when(hours)
    local day = math.floor(hours / 24) + 1
    local h = math.floor(hours % 24)
    local m = math.floor((hours * 60) % 60)
    return string.format("Day %d %02d:%02d", day, h, m)
end

-- ---------------------------------------------------------------- compose

RMCompose = ISCollapsableWindow:derive("RMCompose")

function RMCompose:new(x, y, data, toKey)
    local o = ISCollapsableWindow.new(self, x, y, 440, 300)
    o.title = "New message"
    o.resizable = false
    o.data = data
    o.toKey = toKey
    return o
end

function RMCompose:createChildren()
    ISCollapsableWindow.createChildren(self)
    local top = self:titleBarHeight() + 8

    self.toLabel = ISLabel:new(10, top + 4, 20, "To:", 1, 1, 1, 1, UIFont.Small, true)
    self.toLabel:initialise()
    self:addChild(self.toLabel)

    self.combo = ISComboBox:new(50, top, 380, 24, nil, nil)
    self.combo:initialise()
    self:addChild(self.combo)
    for _, m in ipairs(self.data.masts) do
        if m.key ~= self.data.key then
            local label = m.name .. (m.faction ~= "" and (" [" .. m.faction .. "]") or "")
            if not m.on then label = label .. " (offline)" end
            self.combo:addOptionWithData(label, m.key)
        end
    end
    if self.toKey then self.combo:setSelectedData(self.toKey) end

    self.text = ISTextEntryBox:new("", 10, top + 36, 420, 150)
    self.text:initialise()
    self.text:instantiate()
    self.text:setMultipleLine(true)
    self.text:setMaxLines(12)
    self:addChild(self.text)

    self.send = ISButton:new(10, top + 196, 100, 26, "Send", self, RMCompose.onSend)
    self.send:initialise()
    self:addChild(self.send)
    self.cancel = ISButton:new(120, top + 196, 100, 26, "Cancel", self, RMCompose.close)
    self.cancel:initialise()
    self:addChild(self.cancel)
end

function RMCompose:onSend()
    local to = self.combo:getSelectedData()
    if not to then say("There is no other mast to send to.") return end
    local body = self.text:getText()
    if not body or body:match("^%s*$") then say("I should write something first.") return end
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
    local o = ISCollapsableWindow.new(self, x, y, 520, 440)
    o.title = data.name .. (data.faction ~= "" and ("  [" .. data.faction .. "]") or "")
    o.resizable = false
    o.data = data
    return o
end

function RMInbox:createChildren()
    ISCollapsableWindow.createChildren(self)
    local top = self:titleBarHeight() + 8
    local d = self.data

    if not d.canRead then
        self.note = ISLabel:new(10, top, 20, "The messages stored here are private to this mast's owners.",
            1, 1, 1, 1, UIFont.Small, true)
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
            local who = m.from .. (m.faction ~= "" and (" [" .. m.faction .. "]") or "")
            self.list:addItem((m.new and "* " or "") .. when(m.d or m.t) .. "   " .. who, m)
        end

        self.body = ISTextEntryBox:new("", 10, top + 180, 500, 160)
        self.body:initialise()
        self.body:instantiate()
        self.body:setMultipleLine(true)
        self.body:setEditable(false)
        self:addChild(self.body)
        if #d.messages == 0 then self.body:setText("No messages.") end
    end

    local y = top + 350
    local function btn(x, w, title, fn)
        local b = ISButton:new(x, y, w, 26, title, self, fn)
        b:initialise()
        self:addChild(b)
        return b
    end
    btn(10, 100, "New message", RMInbox.onCompose)
    if d.canRead then
        self.replyBtn = btn(120, 80, "Reply", RMInbox.onReply)
        self.delBtn = btn(210, 80, "Delete", RMInbox.onDelete)
        btn(300, 80, "Rename", RMInbox.onRename)
    end
    btn(430, 80, "Close", RMInbox.close)
end

function RMInbox:onPick(msg)
    if not msg then return end
    self.picked = msg
    self.body:setText(msg.text .. "\n\n-- " .. msg.sender .. ", " .. msg.from)
end

function RMInbox:onCompose()
    RadioMastUI.openCompose(self.data, nil)
end

function RMInbox:onReply()
    if self.picked then RadioMastUI.openCompose(self.data, self.picked.fromKey) else say("Pick a message first.") end
end

function RMInbox:onDelete()
    if not self.picked then say("Pick a message first.") return end
    sendClientCommand(getPlayer(), "RadioMast", "delete", { key = self.data.key, id = self.picked.id })
end

function RMInbox:onRename()
    local modal = ISTextBox:new(self:getX() + 40, self:getY() + 60, 320, 120, "Mast name:", self.data.name,
        self, RMInbox.onRenameDone)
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

-- ---------------------------------------------------------------- plumbing

function RadioMastUI.openCompose(data, toKey)
    if RadioMastUI.compose then RadioMastUI.compose:close() end
    local w = RMCompose:new(getCore():getScreenWidth() / 2 - 100, getCore():getScreenHeight() / 2 - 120, data, toKey)
    w:initialise()
    w:addToUIManager()
    RadioMastUI.compose = w
end

function RadioMastUI.showInbox(data)
    local x, y = getCore():getScreenWidth() / 2 - 260, getCore():getScreenHeight() / 2 - 220
    if RadioMastUI.inbox then
        x, y = RadioMastUI.inbox:getX(), RadioMastUI.inbox:getY()
        RadioMastUI.inbox:close()
    end
    local w = RMInbox:new(x, y, data)
    w:initialise()
    w:addToUIManager()
    RadioMastUI.inbox = w
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= "RadioMast" then return end
    if command == "inbox" then
        RadioMastUI.showInbox(args)
        if RadioMastUI.compose then RadioMastUI.compose.data = args end
    elseif command == "sent" then
        if args.queued then
            say(tostring(args.to) .. " has no power. The message will arrive when it comes back on.")
        else
            say("Message sent to " .. tostring(args.to) .. ".")
        end
        if RadioMastUI.compose then RadioMastUI.compose:close() end
    elseif command == "alert" then
        local p = getPlayer()
        if p then pcall(p.setHaloNote, p, "New message at " .. tostring(args.name), 255, 90, 80, 300) end
    elseif command == "problem" then
        say(args.msg or "That didn't work.")
    end
end)

-- ---------------------------------------------------------------- right-click entry

-- sprite of any piece -> where the mast square is relative to it
local OFFSET = { [RadioMast.MAST_SPRITE] = { 0, 0, 0 }, [RadioMast.MAST_SPRITE_ALERT] = { 0, 0, 0 } }
for _, p in ipairs(RadioMast.PIECES) do OFFSET[p[4]] = { p[1], p[2], p[3] } end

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
            context:addOption("Mast Messages", getSpecificPlayer(playerNum), function(p)
                sendClientCommand(p, "RadioMast", "open", { key = key })
            end)
            return
        end
    end
end)
