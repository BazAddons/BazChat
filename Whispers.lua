-- SPDX-License-Identifier: MIT
---------------------------------------------------------------------------
-- BazChat: whisper windows
--
-- With "Whisper windows" on, each whisper conversation (a character or a
-- Battle.net friend) gets a small window of its own: the messages as
-- bubbles, yours on the right and theirs on the left, and a box at the
-- bottom to answer in. Windows you put away wait as names above the chat
-- window and flash when something new arrives.
--
-- Whispers are read from the game's chat events, so they arrive exactly
-- as the game sends them. Unless "Also show whispers in chat tabs" is on,
-- the chat tabs leave them out (a chat filter), and BazChat plays the
-- whisper sound and sets the reply target the game would have.
--
-- Conversations are kept for the character (BazChatWhispers). Battle.net
-- friends are kept by BattleTag, which stays the same between sessions.
-- Secret messages (in some instances) are shown but never kept.
---------------------------------------------------------------------------
local host = BazChat
local Format, Window = host.Format, host.Window
local Skin = host.BazSkin

local Whispers = {}
host.Whispers = Whispers

local EVENTS = {
    CHAT_MSG_WHISPER = { me = false, kind = "WHISPER" },
    CHAT_MSG_WHISPER_INFORM = { me = true, kind = "WHISPER" },
    CHAT_MSG_BN_WHISPER = { me = false, bn = true, kind = "BN_WHISPER" },
    CHAT_MSG_BN_WHISPER_INFORM = { me = true, bn = true, kind = "BN_WHISPER" },
}

local WIDTH, HEIGHT = 320, 340
local TITLE, INPUT = 26, 30
-- One inset from every window edge for the messages and the input, deep
-- enough to clear the frame's border; the gap between the newest message
-- and the input; the room the resize grip takes in the corner; and the
-- text's inset inside the rounded input (its corner radius).
local EDGE, ABOVE_INPUT, GRIP = 16, 12, 14
local INPUT_TEXT = INPUT / 2
-- The title bar's controls: their size, the line through the middle of the
-- bar they center on, and the gap between them.
local CONTROL, TITLE_MID, CONTROL_GAP = 18, 12, 4
local BUBBLE_X, BUBBLE_Y, RADIUS = 9, 6, 9
-- A time under a bubble: its gap from the bubble, the room it takes, and
-- how far in from the bubble's corner it sits (clear of the rounding).
local TIME_GAP, TIME_ROW, TIME_IN = 4, 20, RADIUS
local MINE, THEIRS = { 0.16, 0.45, 0.96 }, { 0.24, 0.24, 0.26 }
local GROUP_GAP = 300   -- seconds: a longer pause starts a new group
local TEST = "p:bazbot (test)"   -- /bazchat test's pretend conversation

local windows = {}   -- [key] = window frame
local live = {}      -- [key] = { list, bnID, display }: this session's view
local docked = {}    -- keys waiting above the chat window, in order
local dock

local function IsSecret(value) return Format.IsSecret(value) end
local function On() return host:Get("enabled") and host:Get("whisperWindows") end

local function Store()
    BazChatWhispers = type(BazChatWhispers) == "table" and BazChatWhispers or {}
    return BazChatWhispers
end

---------------------------------------------------------------------------
-- Who a whisper is with
---------------------------------------------------------------------------

local function AccountInfo(bnID)
    if not bnID or IsSecret(bnID) then return end
    local get = C_BattleNet and C_BattleNet.GetAccountInfoByID
    return get and get(bnID)
end

-- A Battle.net friend's current id and name, found by BattleTag.
local function FindFriend(tag)
    local count = BNGetNumFriends and BNGetNumFriends() or 0
    local get = C_BattleNet and C_BattleNet.GetFriendAccountInfo
    if not get then return end
    for i = 1, count do
        local info = get(i)
        if info and info.battleTag == tag then return info.bnetAccountID, info.accountName end
    end
end

-- The conversation a whisper belongs to: its key, and the name to send to
-- (a character) or the BattleTag (a friend). Nil when the game hides who
-- it's from, and then it stays in the chat tabs.
local function KeyFor(event, name, bnID)
    local info = EVENTS[event]
    if not info then return end
    if info.bn then
        local account = AccountInfo(bnID)
        local tag = account and account.battleTag
        if type(tag) == "string" and not IsSecret(tag) then return "bn:" .. tag, tag end
        return
    end
    if type(name) ~= "string" or IsSecret(name) or name == "" then return end
    return "p:" .. name:lower(), name
end
Whispers.KeyFor = KeyFor

local function Short(name)
    if Ambiguate then return Ambiguate(name, "short") end
    return (name:gsub("%-.*", ""))
end

local function Live(key)
    local view = live[key]
    if view then return view end
    view = { list = {} }
    local saved = Store()[key]
    if saved and type(saved.list) == "table" then
        for _, e in ipairs(saved.list) do view.list[#view.list + 1] = { t = e.t, text = e.text, me = e.me } end
    end
    live[key] = view
    return view
end

-- The name a conversation shows: a friend's name, a character's name
-- without the realm when it's yours.
function Whispers.Title(key)
    local saved, view = Store()[key], Live(key)
    if not saved then return "" end
    if saved.bn then
        if view.display then return view.display end
        local _, accountName = FindFriend(saved.name)
        if accountName then view.display = accountName; return accountName end
        return (saved.name:gsub("#.*", ""))
    end
    return Short(saved.name)
end

local function Conversation(key, name, bn)
    local store = Store()
    local saved = store[key]
    if not saved then
        saved = { name = name, bn = bn or nil, list = {} }
        store[key] = saved
    end
    return saved
end

---------------------------------------------------------------------------
-- Bubbles
---------------------------------------------------------------------------

local function HookLinks(target)
    target:SetHyperlinksEnabled(true)
    target:SetScript("OnHyperlinkClick", function(_, link, text, mouse) SetItemRef(link, text, mouse, DEFAULT_CHAT_FRAME) end)
    target:SetScript("OnHyperlinkEnter", function(self, link)
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then GameTooltip:Show() else GameTooltip:Hide() end
    end)
    target:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
end

local function Bubble(win, index)
    local bubble = win.bubbles[index]
    if bubble then return bubble end
    bubble = CreateFrame("Frame", nil, win.area)
    bubble.shape = Skin.CreateRounded(bubble, RADIUS)
    bubble.text = bubble:CreateFontString(nil, "OVERLAY")
    bubble.text:SetPoint("TOPLEFT", BUBBLE_X, -BUBBLE_Y)
    bubble.text:SetJustifyH("LEFT")
    bubble.text:SetWordWrap(true)
    bubble.time = bubble:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    HookLinks(bubble)
    win.bubbles[index] = bubble
    return bubble
end

-- Newest at the bottom, each bubble as wide as its text up to about three
-- quarters of the window. A time sits under the last bubble of each run
-- from one side.
function Whispers:Render(key)
    local win = windows[key]
    if not win or not win:IsShown() then return end
    local list = Live(key).list
    local areaWidth, areaHeight = win.area:GetWidth(), win.area:GetHeight()
    local maxText = math.max(60, math.floor(areaWidth * 0.75) - BUBBLE_X * 2)
    local style = host:Get("timestamps")
    if style == "none" then style = nil end
    local y, used = 0, 0
    local last = #list - (win.offset or 0)
    for i = last, 1, -1 do
        if y > areaHeight then break end
        local entry = list[i]
        local newer = list[i + 1]
        used = used + 1
        local bubble = Bubble(win, used)
        local side = entry.me and "RIGHT" or "LEFT"
        Window.StyleText(bubble.text)
        bubble.text:SetShadowOffset(0, 0)
        bubble.text:SetWidth(maxText)
        bubble.text:SetHeight(0)
        bubble.text:SetText(entry.text)
        local width = maxText
        if not entry.secret then
            local measure = bubble.text.GetUnboundedStringWidth or bubble.text.GetStringWidth
            width = math.min(maxText, math.ceil(measure(bubble.text)) + 1)
        end
        bubble.text:SetWidth(width)
        local height = math.ceil(bubble.text:GetStringHeight())
        local color = entry.me and MINE or THEIRS
        bubble.shape:SetColor(color[1], color[2], color[3], 1)
        bubble.text:SetTextColor(1, 1, 1)
        -- Where one side's run ends (or a long pause), a time underneath.
        local ends = not newer or newer.me ~= entry.me or (newer.t or 0) - (entry.t or 0) > GROUP_GAP
        local timeText = ends and style and entry.t and Format.Time(entry.t, style) or ""
        if newer and newer.me ~= entry.me then y = y + 6 end
        if timeText ~= "" then y = y + TIME_ROW end
        bubble.time:SetText(timeText)
        bubble.time:ClearAllPoints()
        bubble.time:SetPoint("TOP" .. side, bubble, "BOTTOM" .. side, entry.me and -TIME_IN or TIME_IN, -TIME_GAP)
        bubble:SetSize(width + BUBBLE_X * 2, height + BUBBLE_Y * 2)
        bubble:ClearAllPoints()
        bubble:SetPoint("BOTTOM" .. side, win.area, "BOTTOM" .. side, 0, y)
        bubble:Show()
        y = y + height + BUBBLE_Y * 2 + 3
    end
    for i = used + 1, #win.bubbles do win.bubbles[i]:Hide() end
    win.newer:SetShown((win.offset or 0) > 0)
end

---------------------------------------------------------------------------
-- Windows
---------------------------------------------------------------------------

local function SavePosition(win)
    local positions = host:Get("whisperPositions") or {}
    local point, _, relativePoint, x, y = win:GetPoint(1)
    positions[win.key] = { point = point, relativePoint = relativePoint, x = x, y = y,
        w = math.floor(win:GetWidth() + 0.5), h = math.floor(win:GetHeight() + 0.5) }
    host:Set("whisperPositions", positions)
end

local function Place(win)
    local pos = (host:Get("whisperPositions") or {})[win.key]
    win:ClearAllPoints()
    if pos and pos.point then
        win:SetSize(pos.w or WIDTH, pos.h or HEIGHT)
        win:SetPoint(pos.point, UIParent, pos.relativePoint or pos.point, pos.x or 0, pos.y or 0)
    else
        -- New conversations cascade from the middle of the screen.
        local open = 0
        for _, other in pairs(windows) do if other ~= win and other:IsShown() then open = open + 1 end end
        win:SetSize(WIDTH, HEIGHT)
        win:SetPoint("CENTER", UIParent, "CENTER", -220 + open * 26, 120 - open * 26)
    end
end

function Whispers:Dress(win)
    local look = host:Get("look")
    local alpha = tonumber(host:Get("bgOpacity")) or 0.75
    Window.Dress(win, look, alpha)
    if win.minimalBg then win.minimalBg:SetAlpha(alpha * 0.8) end
    -- Inside the corner, on the title bar's middle, lined up with the input.
    win.close:ClearAllPoints()
    win.close:SetPoint("RIGHT", win, "TOPRIGHT", -EDGE, -TITLE_MID)
    Window.StyleBoxFont(win.input)
    Window.StyleText(win.input.placeholder)
    win.input.placeholder:SetShadowOffset(0, 0)
    win.input.placeholder:SetTextColor(0.5, 0.5, 0.5)
end

local function Send(key, text)
    local saved = Store()[key]
    if not saved or text == "" then return end
    -- The pretend conversation sends nothing: the line just shows.
    if key == TEST then return Whispers:Add(key, { t = time(), text = text, me = true }) end
    if saved.bn then
        local view = Live(key)
        local id = view.bnID or FindFriend(saved.name)
        if not id then return host:Print(Whispers.Title(key) .. " isn't online.") end
        local send = (C_BattleNet and C_BattleNet.SendWhisper) or BNSendWhisper
        send(id, text)
    else
        local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        send(text, "WHISPER", nil, saved.name)
    end
end

local function Build(key)
    local win = CreateFrame("Frame", nil, UIParent)
    win.key, win.bubbles, win.offset = key, {}, 0
    win:SetFrameStrata("MEDIUM")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:SetResizable(true)
    if win.SetResizeBounds then win:SetResizeBounds(220, 200, 700, 900) end
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePosition(self) end)

    win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.title:SetJustifyH("LEFT")

    win.close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    win.close:SetSize(CONTROL, CONTROL)
    win.close:SetScript("OnClick", function() Whispers:Close(key) end)
    -- Put away: the window waits as a name above the chat window.
    win.away = CreateFrame("Button", nil, win)
    win.away:SetSize(CONTROL, CONTROL)
    win.away:SetPoint("RIGHT", win.close, "LEFT", -CONTROL_GAP, 0)
    -- A drawn bar rather than a "-", which sits on the font's baseline.
    win.away.bar = win.away:CreateTexture(nil, "OVERLAY")
    win.away.bar:SetSize(8, 2)
    win.away.bar:SetPoint("CENTER")
    win.away.bar:SetColorTexture(1, 0.82, 0)
    win.away:SetScript("OnClick", function() Whispers:PutAway(key) end)
    win.away:SetScript("OnEnter", function(self)
        self.bar:SetColorTexture(1, 1, 1)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Put away", 1, 1, 1)
        GameTooltip:AddLine("Waits as a name above the chat window.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    win.away:SetScript("OnLeave", function(self)
        self.bar:SetColorTexture(1, 0.82, 0)
        GameTooltip:Hide()
    end)

    -- The name, in from the left edge as far as the X is from the right.
    win.title:SetPoint("LEFT", win, "TOPLEFT", EDGE, -TITLE_MID)
    win.title:SetPoint("RIGHT", win.away, "LEFT", -CONTROL_GAP, 0)

    win.area = CreateFrame("Frame", nil, win)
    win.area:SetPoint("TOPLEFT", win, "TOPLEFT", EDGE, -(TITLE + 6))
    win.area:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -EDGE, EDGE + INPUT + ABOVE_INPUT)
    win.area:SetClipsChildren(true)
    win.area:EnableMouse(true)
    win.area:EnableMouseWheel(true)
    win.area:SetScript("OnMouseWheel", function(_, delta)
        local count = #Live(key).list
        if IsShiftKeyDown() then win.offset = delta > 0 and math.max(0, count - 1) or 0
        else win.offset = math.max(0, math.min(math.max(0, count - 1), win.offset + delta)) end
        Whispers:Render(key)
    end)
    win.area:SetScript("OnMouseUp", function() win.input:SetFocus() end)

    win.newer = CreateFrame("Button", nil, win)
    win.newer:SetSize(20, 20)
    win.newer:SetPoint("BOTTOMRIGHT", win.area, "BOTTOMRIGHT", 0, 0)
    win.newer:SetFrameLevel(win.area:GetFrameLevel() + 5)
    win.newer:SetNormalAtlas("common-dropdown-a-button")
    win.newer:SetHighlightAtlas("common-dropdown-a-button-hover")
    win.newer:SetPushedAtlas("common-dropdown-a-button-pressed")
    win.newer:SetScript("OnClick", function() win.offset = 0; Whispers:Render(key) end)
    win.newer:Hide()

    local input = CreateFrame("EditBox", nil, win)
    input:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", EDGE, EDGE)
    input:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -EDGE, EDGE)
    input:SetHeight(INPUT)
    input:SetAutoFocus(false)
    input:SetFontObject(ChatFontNormal)
    input:SetMaxLetters(255)
    input:SetTextInsets(INPUT_TEXT, INPUT_TEXT, 0, 0)
    input.shape = Skin.CreateRounded(input, INPUT / 2)
    input.shape:SetColor(0, 0, 0, 0.45)
    input.placeholder = input:CreateFontString(nil, "OVERLAY")
    input.placeholder:SetPoint("LEFT", INPUT_TEXT, 0)
    input.placeholder:SetTextColor(0.5, 0.5, 0.5)
    local function Placeholder()
        input.placeholder:SetShown(input:GetText() == "" and not input:HasFocus())
    end
    input:SetScript("OnEnterPressed", function(self)
        local text = self:GetText()
        self:SetText("")
        Window.RememberLine(self, text)
        Send(key, text)
    end)
    input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    input:SetScript("OnEditFocusGained", function(self) Whispers.focused = self; Placeholder() end)
    input:SetScript("OnEditFocusLost", function(self)
        if Whispers.focused == self then Whispers.focused = nil end
        Placeholder()
    end)
    input:SetScript("OnTextChanged", Placeholder)
    win.input = input

    local grip = CreateFrame("Button", nil, win)
    -- Tucked into the corner, diagonal to the input's rounded end.
    grip:SetSize(GRIP, GRIP)
    grip:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -(EDGE - GRIP), EDGE - GRIP)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() win:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() win:StopMovingOrSizing(); SavePosition(win) end)
    win:SetScript("OnSizeChanged", function() Whispers:Render(key) end)

    windows[key] = win
    Place(win)
    return win
end

function Whispers:Window(key) return windows[key] end

---------------------------------------------------------------------------
-- Waiting above the chat window
---------------------------------------------------------------------------

-- Each waiting conversation is a tab on top of the chat window, the game's
-- own top tab (the Appearances window's "Items"). An unread one wears the
-- tab's raised gold look and its name pulses; it stays clickable.
local function TabLook(tab, raised)
    if tab.raised == raised then return end
    tab.raised = raised
    for _, part in ipairs({ tab.Left, tab.Middle, tab.Right }) do part:SetShown(not raised) end
    for _, part in ipairs({ tab.LeftActive, tab.MiddleActive, tab.RightActive }) do part:SetShown(raised) end
    tab.Text:ClearAllPoints()
    tab.Text:SetPoint("CENTER", tab, "CENTER", 0, raised and -4 or -8)
end

local function DockButton(index)
    dock.buttons = dock.buttons or {}
    local button = dock.buttons[index]
    if button then return button end
    button = CreateFrame("Button", nil, dock, "PanelTopTabButtonTemplate")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnEvent", nil)
    button:SetScript("OnShow", nil)
    button:SetScript("OnClick", function(self, mouse)
        if mouse == "RightButton" then Whispers:Close(self.key)
        else Whispers:Open(self.key, true) end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(Whispers.Title(self.key), 1, 1, 1)
        GameTooltip:AddLine("Click to open. Right-click to close.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button.raised = nil
    TabLook(button, false)
    dock.buttons[index] = button
    return button
end

-- The tabs fade with the chat window's frame, except an unread one, which
-- stays in full view until it's opened.
local flashing = {}
local function UpdateDock()
    if not dock then
        local chat = Window:Frame()
        if not chat then return end
        dock = CreateFrame("Frame", nil, chat)
        dock:SetSize(10, 26)
        dock:SetPoint("BOTTOMLEFT", chat, "TOPLEFT", 10, 4)
        -- Behind the chat window, the way a panel's tabs tuck under its
        -- border: one stratum below the window, so all of its frame and
        -- border draw over the tabs.
        local below = { MEDIUM = "LOW", HIGH = "MEDIUM", DIALOG = "HIGH", FULLSCREEN = "DIALOG",
            FULLSCREEN_DIALOG = "FULLSCREEN", TOOLTIP = "FULLSCREEN_DIALOG", LOW = "BACKGROUND" }
        dock:SetFrameStrata(below[chat:GetFrameStrata()] or "BACKGROUND")
        if Window.AddAwake then Window.AddAwake(dock) end
        dock:SetScript("OnUpdate", function(self, elapsed)
            self.clock = (self.clock or 0) + elapsed
            local glow = (math.sin(self.clock * 4) + 1) / 2
            local fade = Window.FadeLevel and Window.FadeLevel() or 1
            for _, button in ipairs(self.buttons or {}) do
                if button:IsShown() then
                    local unread = flashing[button.key]
                    TabLook(button, unread and true or false)
                    if unread then
                        button.Text:SetTextColor(1, 0.82 + 0.18 * glow, 0.3 + 0.7 * glow)
                        button:SetAlpha(1)
                    else
                        button.Text:SetTextColor(1, 0.82, 0)
                        button:SetAlpha(fade)
                    end
                end
            end
        end)
    end
    local x = 0
    for i, key in ipairs(docked) do
        local button = DockButton(i)
        button.key = key
        button:SetText(Whispers.Title(key))
        PanelTemplates_TabResize(button, 0, nil, nil, 160)
        button:ClearAllPoints()
        button:SetPoint("BOTTOMLEFT", dock, "BOTTOMLEFT", x, 0)
        button:Show()
        x = x + button:GetWidth() + 3
    end
    for i = #docked + 1, #(dock.buttons or {}) do dock.buttons[i]:Hide() end
    dock:SetWidth(math.max(10, x))
    dock:SetShown(#docked > 0)
end
Whispers.UpdateDock = UpdateDock

local function Undock(key)
    for i, k in ipairs(docked) do
        if k == key then table.remove(docked, i); break end
    end
    flashing[key] = nil
end

function Whispers:Open(key, focus)
    local win = windows[key] or Build(key)
    -- Windows are reused after Forget. Attach the current conversation's
    -- list each time, while installing the arrow handlers just once.
    local saved = Store()[key]
    if saved then
        saved.typed = type(saved.typed) == "table" and saved.typed or {}
        if win.input.bazRecall ~= saved.typed then Window.Remember(win.input, saved.typed, true) end
    end
    Undock(key)
    self:Dress(win)
    win.title:SetText(Whispers.Title(key))
    win.input.placeholder:SetText("Message " .. Whispers.Title(key))
    win.offset = 0
    win:Show()
    win:Raise()
    self:Render(key)
    if focus then win.input:SetFocus() end
    UpdateDock()
    return win
end

function Whispers:PutAway(key, flash)
    if windows[key] then windows[key]:Hide() end
    local found = false
    for _, k in ipairs(docked) do if k == key then found = true end end
    if not found then docked[#docked + 1] = key end
    if flash then flashing[key] = true end
    UpdateDock()
end

function Whispers:Close(key)
    if windows[key] then windows[key]:Hide() end
    Undock(key)
    UpdateDock()
    if key == TEST then Store()[key], live[key] = nil, nil end
end

function Whispers.Docked() return docked end
function Whispers.Flashing(key) return flashing[key] end

---------------------------------------------------------------------------
-- Messages arriving
---------------------------------------------------------------------------

function Whispers:Add(key, entry)
    local list = Live(key).list
    list[#list + 1] = entry
    while #list > 600 do table.remove(list, 1) end
    local saved = Store()[key]
    if host:Get("history") and not entry.secret and saved then
        saved.list[#saved.list + 1] = { t = entry.t, text = entry.text, me = entry.me or nil }
        local keep = tonumber(host:Get("whisperLines")) or 100
        while #saved.list > keep do table.remove(saved.list, 1) end
    end
    local win = windows[key]
    if win and win:IsShown() then
        -- Scrolled up, the view stays where it is.
        if win.offset > 0 then win.offset = win.offset + 1 end
        self:Render(key)
    end
end

local lastSound = -10
function Whispers:OnEvent(event, ...)
    if not On() then return end
    local info = EVENTS[event]
    local text, name = ...
    local bnID = select(13, ...)
    local key, who = KeyFor(event, name, bnID)
    if not key then return end
    Conversation(key, who, info.bn)
    local view = Live(key)
    if info.bn and bnID then
        view.bnID = bnID
        local account = AccountInfo(bnID)
        if account and account.accountName then view.display = account.accountName end
    end
    self:Add(key, { t = time(), text = text, me = info.me, secret = IsSecret(text) or nil })

    -- What the game would have done had the whisper reached its chat.
    if not info.me and not host:Get("whisperInChat") then
        if GetTime() - lastSound > 3 and SOUNDKIT and SOUNDKIT.TELL_MESSAGE then PlaySound(SOUNDKIT.TELL_MESSAGE) end
        lastSound = GetTime()
        if ChatFrameUtil and ChatFrameUtil.SetLastTellTarget and not IsSecret(name) then
            pcall(ChatFrameUtil.SetLastTellTarget, name, info.kind)
        end
    end

    local win = windows[key]
    if win and win:IsShown() then return end
    local waiting = false
    for _, k in ipairs(docked) do if k == key then waiting = true end end
    -- A new conversation opens (out of combat); one put away flashes.
    if not waiting and (info.me or host:Get("whisperPopup")) and not InCombatLockdown() then
        self:Open(key)
    else
        self:PutAway(key, not info.me)
    end
end

-- Leaves whispers out of the chat tabs while they have windows.
local function Filter(_, event, _, name, ...)
    if not On() or host:Get("whisperInChat") then return false end
    return KeyFor(event, name, select(11, ...)) ~= nil
end
Whispers.Filter = Filter

-- Shift-click a link while typing in a whisper window: it goes there.
local lastLink, lastLinkTime
local function InsertLink(text)
    local box = Whispers.focused
    if not box or not text or not box:HasFocus() then return end
    if text == lastLink and lastLinkTime == GetTime() then return end
    lastLink, lastLinkTime = text, GetTime()
    box:Insert(text)
end

function Whispers:Start()
    if self.started then return end
    self.started = true
    local events = CreateFrame("Frame")
    for event in pairs(EVENTS) do events:RegisterEvent(event) end
    events:SetScript("OnEvent", function(_, event, ...) Whispers:OnEvent(event, ...) end)
    local addFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    if addFilter then
        for event in pairs(EVENTS) do addFilter(event, Filter) end
    end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", InsertLink) end
    if ChatEdit_InsertLink and ChatEdit_InsertLink ~= (ChatFrameUtil and ChatFrameUtil.InsertLink) then
        hooksecurefunc("ChatEdit_InsertLink", InsertLink)
    end
end

-- /bazchat test: a pretend conversation, waiting as an unread tab, to see
-- the tabs and the window without anyone whispering. Nothing is sent, and
-- it isn't kept: close it with a right-click on its tab.
host:AddCommand("test", "show a sample whisper tab and window", function()
    if not On() then return host:Print("Whisper windows are off. Turn them on in settings, on the Whispers page.") end
    local key, name = TEST, "Bazbot (test)"
    Conversation(key, name, false)
    local view = Live(key)
    if #view.list == 0 then
        local now = time()
        for i, line in ipairs({
            { false, "Hi! Are you at Sentinel Hill? Could you invite me so I can use a summoning scroll?", -840 },
            { false, "Thank you!", -830 },
            { true, "Sorry, I was away for a moment", -10 },
            { true, "Sending the invite now", -5 },
            { false, "You're the best. See you in Westfall!", 0 },
        }) do
            view.list[i] = { t = now + line[3], text = line[2], me = line[1] }
        end
    end
    Whispers:PutAway(key, true)
    host:Print("A sample whisper is waiting as a tab above the chat window. Click it to open it, right-click it to close it.")
end)

-- /bazchat w Name: a window for a character, to start a conversation.
host:AddCommand("w", "open a whisper window: w Name", function(name)
    if not On() then return host:Print("Whisper windows are off. Turn them on in settings, on the Whispers page.") end
    name = (name or ""):match("^%s*(%S+)")
    if not name then return host:Print("Type a name: /bazchat w Name") end
    local key = "p:" .. name:lower()
    Conversation(key, name, false)
    Whispers:Open(key, true)
end)

function Whispers:Forget()
    -- A waiting conversation may not have built a window yet. Clear the
    -- dock in one pass, without calling Title and recreating live entries.
    wipe(docked)
    wipe(flashing)
    if dock then
        for _, button in ipairs(dock.buttons or {}) do
            button.key = nil
            button:SetText("")
        end
        UpdateDock()
    end
    self.focused, lastLink, lastLinkTime = nil, nil, nil
    for _, win in pairs(windows) do
        win:Hide()
        local input = win.input
        input:ClearFocus()
        input:SetText("")
        if input.bazRecall then wipe(input.bazRecall) end
        input.bazRecall, input.bazRecallAt, input.bazDraft = nil, nil, nil
        -- Only this dedicated box is ours to purge. The main chat input
        -- and its shared command history belong to the normal chat tabs.
        local cleared = input.ClearHistory and pcall(input.ClearHistory, input)
        if not cleared and input.SetHistoryLines then pcall(input.SetHistoryLines, input, 0) end
        win.title:SetText("")
        input.placeholder:SetText("")
        for _, bubble in ipairs(win.bubbles) do
            bubble.text:SetText("")
            bubble.time:SetText("")
            bubble:Hide()
        end
    end
    wipe(live)
    wipe(Store())
end

local LOOKS = { look = true, bgOpacity = true, fontFace = true, fontSize = true, lineSpacing = true, timestamps = true }
host:OnSettingChanged(function(key)
    if key == "whisperWindows" and not host:Get("whisperWindows") then
        for k in pairs(windows) do Whispers:Close(k) end
        wipe(docked)
        UpdateDock()
    end
    if LOOKS[key] or key == "*" then
        for k, win in pairs(windows) do
            if win:IsShown() then Whispers:Dress(win); Whispers:Render(k) end
        end
    end
end)

host:OnInitialize(function()
    if host:Get("enabled") then Whispers:Start() end
end)
