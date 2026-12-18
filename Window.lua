-- SPDX-License-Identifier: MIT
---------------------------------------------------------------------------
-- BazChat: the window
--
--   tabs     the game's chat windows, as tabs along the top. Click one to
--            show it, right-click for the game's own menu for it, drag
--            it left or right to move it (the others slide aside).
--   lines    the messages: the time in a column of its own, then the
--            message, wrapping under itself so every line starts in the
--            same place. Links work as they do in the game's chat.
--   input    the game's own input box, moved in at the bottom.
--
-- Height is counted in lines. The message area is always a whole number
-- of lines tall and messages sit on line boundaries from the bottom up,
-- so the top line is never cut in half. Dragging the top-right corner
-- snaps to whole lines.
---------------------------------------------------------------------------
local host = BazChat
local Format, History, Capture = host.Format, host.History, host.Capture
local Skin = host.BazSkin

local Window = {}
host.Window = Window

local TAB_HEIGHT, INPUT_HEIGHT = 24, 26
local PAD, TIME_GAP = 8, 8
local MAX_BUFFER = 600

local frame, lines, tabBar, grip, newer
local buffers = {}       -- [tabID] = list of entries, oldest first
local tabs, tabButtons = {}, {}
local active = 1
local offset = 0         -- messages scrolled up from the newest
local missed = 0         -- messages that arrived while scrolled up
local rows = {}
local lineHeight, timeWidth = 14, 0
local unread = {}
local styled = {}       -- [input box] = BazChat's art for it

---------------------------------------------------------------------------
-- Messages
---------------------------------------------------------------------------

local function Buffer(id)
    buffers[id] = buffers[id] or {}
    return buffers[id]
end

-- A message the game added to one of its chat windows.
function Window:Add(id, text, r, g, b, when)
    if text == nil then return end
    -- seen: when it arrived this session, for fading old messages. Chat
    -- kept from before a reload has none, so it starts faded.
    local entry = { t = when or time(), r = r or 1, g = g or 1, b = b or 1, seen = not when and GetTime() or nil }
    if Format.IsSecret(text) then
        entry.text, entry.secret = text, true
    else
        entry.text = tostring(text)
    end
    local list = Buffer(id)
    list[#list + 1] = entry
    if #list > MAX_BUFFER then table.remove(list, 1) end
    if not when then History.Add(id, entry) end
    if id == active then
        if offset > 0 then offset = offset + 1; missed = missed + 1 end
        self:QueueRender()
    else
        unread[id] = true
        self:UpdateTabs()
    end
end

-- What a tab holds, oldest first (for copying).
function Window:Entries(id) return Buffer(id or active) end

---------------------------------------------------------------------------
-- Measuring
---------------------------------------------------------------------------

local function FontFile()
    local key = host:Get("fontFace")
    if key and key ~= "game" and host.Theme and host.Theme.FontFaces then
        for _, face in ipairs(host.Theme.FontFaces()) do
            if face.key == key then return face.path end
        end
    end
    return (ChatFontNormal and select(1, ChatFontNormal:GetFont())) or STANDARD_TEXT_FONT
end

local function StyleText(fs)
    fs:SetFont(FontFile(), tonumber(host:Get("fontSize")) or 13, "")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 1)
    fs:SetSpacing(tonumber(host:Get("lineSpacing")) or 0)
end
Window.StyleText = StyleText

-- An input box in the chosen font and size, with the game's "Say:" label
-- and the like beside the text to match.
local function StyleBoxFont(box)
    local file, size = FontFile(), tonumber(host:Get("fontSize")) or 13
    if box.SetFont then box:SetFont(file, size, "") end
    local name = box.GetName and box:GetName()
    for _, part in ipairs({ box.header, box.headerSuffix, box.prompt,
        name and _G[name .. "Header"], name and _G[name .. "HeaderSuffix"], name and _G[name .. "Prompt"] }) do
        if part and part.SetFont then part:SetFont(file, size, "") end
    end
end
Window.StyleBoxFont = StyleBoxFont

-- The height of one line and the width of the time column, for the
-- current font, size and time style.
function Window:Measure()
    local probe = self.probe
    if not probe then
        probe = lines:CreateFontString(nil, "OVERLAY")
        probe:Hide()
        self.probe = probe
    end
    StyleText(probe)
    probe:SetText("Mg")
    -- A line is the text's height plus the gap below it. Wrapped lines in
    -- one message get the same gap (SetSpacing), so the grid holds.
    lineHeight = math.max(1, math.ceil(probe:GetStringHeight())) + (tonumber(host:Get("lineSpacing")) or 0)
    local widest = Format.WidestTime()
    if widest == "" then
        timeWidth = 0
    else
        probe:SetText(widest)
        timeWidth = math.ceil(probe:GetStringWidth()) + TIME_GAP
    end
    return lineHeight, timeWidth
end

function Window.LineHeight() return lineHeight end

-- Room under the messages beyond the usual padding. The game frame's
-- divider stands above the input area, so the messages stop short of it
-- by as much as they start below the title bar.
local function Below()
    return PAD + (host:Get("look") == "game" and 6 or 0)
end

-- The window's full height for a number of lines.
function Window.HeightFor(count)
    return TAB_HEIGHT + PAD + count * lineHeight + Below() + INPUT_HEIGHT
end

-- The nearest whole number of lines for a dragged height.
function Window.LinesFor(height)
    local count = math.floor((height - TAB_HEIGHT - INPUT_HEIGHT - PAD - Below()) / lineHeight + 0.5)
    return math.max(4, math.min(40, count))
end

---------------------------------------------------------------------------
-- Drawing the messages
---------------------------------------------------------------------------

local function Row(index)
    local row = rows[index]
    if row then return row end
    row = {}
    row.time = lines:CreateFontString(nil, "OVERLAY")
    row.time:SetJustifyH("RIGHT")
    row.time:SetJustifyV("TOP")
    row.text = lines:CreateFontString(nil, "OVERLAY")
    row.text:SetJustifyH("LEFT")
    row.text:SetJustifyV("TOP")
    row.text:SetWordWrap(true)
    -- Click a time to copy that message.
    row.button = CreateFrame("Button", nil, lines)
    row.button:SetScript("OnClick", function(self) if self.entry and host.Copy then host.Copy:Open(self.entry) end end)
    row.button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Click to copy this message", 1, 1, 1)
        GameTooltip:Show()
    end)
    row.button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[index] = row
    return row
end

local function HideRow(row)
    row.time:Hide(); row.text:Hide(); row.button:Hide()
end

-- Fills the message area from the bottom up, newest first. Each message
-- takes a whole number of lines; the area clips at its top edge, which is
-- also a line boundary.
function Window:Render()
    if not frame then return end
    local count = tonumber(host:Get("lines")) or 12
    local width = lines:GetWidth()
    local textWidth = math.max(40, width - timeWidth)
    local list = Buffer(active)
    local used, index, shown = 0, #list - offset, 0
    while index >= 1 and used < count do
        local entry = list[index]
        shown = shown + 1
        local row = Row(shown)
        row.entry = entry
        StyleText(row.text)
        StyleText(row.time)
        row.time:SetTextColor(0.55, 0.55, 0.55)
        row.text:SetWidth(textWidth)
        local text = entry.text
        if not entry.secret and host:Get("shortChannels") then text = Format.Shorten(text) end
        row.text:SetText(text)
        row.text:SetTextColor(entry.r, entry.g, entry.b)
        local tall = 1
        if entry.secret then
            row.text:SetMaxLines(1)
        else
            row.text:SetMaxLines(0)
            -- Measured with no height set: a height left from the last
            -- draw would cut the text off to fit, and the cut-off text is
            -- what would be measured.
            row.text:SetHeight(0)
            local height = row.text:GetStringHeight()
            local gap = tonumber(host:Get("lineSpacing")) or 0
            if not Format.IsSecret(height) then tall = math.max(1, math.floor((height + gap) / lineHeight + 0.5)) end
        end
        row.text:SetHeight(tall * lineHeight)
        row.text:ClearAllPoints()
        row.text:SetPoint("BOTTOMLEFT", lines, "BOTTOMLEFT", timeWidth, used * lineHeight)
        row.text:Show()
        if timeWidth > 0 then
            row.time:SetText(Format.Time(entry.t))
            row.time:SetWidth(timeWidth - TIME_GAP)
            row.time:SetHeight(lineHeight)
            row.time:ClearAllPoints()
            row.time:SetPoint("TOPLEFT", row.text, "TOPLEFT", -timeWidth, 0)
            row.time:Show()
            row.button.entry = entry
            row.button:ClearAllPoints()
            row.button:SetAllPoints(row.time)
            row.button:SetShown(not entry.secret)
        else
            row.time:Hide(); row.button:Hide()
        end
        used = used + tall
        index = index - 1
    end
    for i = shown + 1, #rows do HideRow(rows[i]) end
    self.shownRows = shown
    if offset == 0 then missed = 0 end
    if newer then
        newer:SetShown(offset > 0)
        newer.count:SetText(missed > 0 and (missed == 1 and "1 new" or missed .. " new") or "")
    end
end

local pending
function Window:QueueRender()
    if pending then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        Window:Render()
    end)
end

function Window:Scroll(delta)
    local list = Buffer(active)
    if IsShiftKeyDown() then
        offset = delta > 0 and math.max(0, #list - 1) or 0
    else
        offset = math.max(0, math.min(#list - 1, offset + delta))
    end
    self:Render()
end

function Window:ScrollToNewest() offset = 0; self:Render() end
function Window.Offset() return offset end
function Window.Missed() return missed end

---------------------------------------------------------------------------
-- Tabs
---------------------------------------------------------------------------

-- Each tab keeps its own button, whatever its place: while a tab is
-- dragged, the buttons move and never trade names.
local buttonFor = {}     -- [tabID] = its button
local function TabButton(id)
    local button = buttonFor[id]
    if button then return button end
    button = CreateFrame("Button", nil, tabBar)
    button.id = id
    button:SetHeight(TAB_HEIGHT)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.text:SetPoint("CENTER", 0, 1)
    button.line = button:CreateTexture(nil, "ARTWORK")
    button.line:SetHeight(2)
    button.line:SetPoint("BOTTOMLEFT", 4, 2)
    button.line:SetPoint("BOTTOMRIGHT", -4, 2)
    button.line:SetColorTexture(1, 0.82, 0, 0.9)
    button:SetScript("OnClick", function(self, mouse)
        if mouse == "RightButton" then
            Capture.OpenTabMenu(self.id)
        else
            Window:Select(self.id)
        end
    end)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function(self) Window:StartTabDrag(self) end)
    button:SetScript("OnDragStop", function(self) Window:EndTabDrag(self) end)
    buttonFor[id] = button
    tabButtons[#tabButtons + 1] = button
    return button
end

---------------------------------------------------------------------------
-- Moving tabs: drag one left or right. It follows the mouse along the bar
-- (never up or down), the others slide over to make room, and where it's
-- let go is kept (tabOrder).
---------------------------------------------------------------------------

local dragging          -- the tab button being dragged
local settling          -- just let go: tabs slide home rather than jump
local SLIDE = 14        -- how quickly tabs slide into place

local function PlaceTab(button)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", tabBar, "TOPLEFT", button.x, 0)
end

local function CursorX()
    local x = GetCursorPosition()
    return x / tabBar:GetEffectiveScale()
end

function Window:StartTabDrag(button)
    dragging = button
    button.grab = CursorX() - button.x
    button:SetFrameLevel(tabBar:GetFrameLevel() + 10)
end

-- Where the dragged tab belongs: after every other tab whose middle its
-- middle has passed.
local function DragTo(button)
    local others, total = {}, 0
    for _, tab in ipairs(tabs) do
        if tab.id ~= button.id then others[#others + 1] = tab end
    end
    for _, b in ipairs(tabButtons) do if b:IsShown() then total = total + (b.w or 0) end end
    button.x = math.max(PAD, math.min(PAD + total - button.w, CursorX() - button.grab))
    PlaceTab(button)
    local middle, x, index = button.x + button.w / 2, PAD, 1
    local dragged
    for _, tab in ipairs(tabs) do if tab.id == button.id then dragged = tab end end
    for _, tab in ipairs(others) do
        local width = 0
        for _, b in ipairs(tabButtons) do if b.id == tab.id and b:IsShown() then width = b.w end end
        if middle > x + width / 2 then index = index + 1 end
        x = x + width
    end
    table.insert(others, index, dragged)
    local changed = false
    for i, tab in ipairs(others) do if tabs[i] ~= tab then changed = true end end
    if changed then
        tabs = others
        Window:UpdateTabs()
    end
end

function Window:EndTabDrag(button)
    if dragging ~= button then return end
    dragging = nil
    button:SetFrameLevel(tabBar:GetFrameLevel() + 1)
    local order = {}
    for _, tab in ipairs(tabs) do order[#order + 1] = tab.id end
    host:Set("tabOrder", order)
    settling = true
    self:UpdateTabs()
    settling = false
end

-- Each frame: the dragged tab follows the mouse; the rest slide toward
-- their places.
function Window:SlideTabs(elapsed)
    if dragging then DragTo(dragging) end
    local step = math.min(1, (elapsed or 0) * SLIDE)
    for _, button in ipairs(tabButtons) do
        if button ~= dragging and button:IsShown() and button.x ~= button.targetX then
            local gap = button.targetX - button.x
            button.x = math.abs(gap) < 0.5 and button.targetX or button.x + gap * step
            PlaceTab(button)
        end
    end
end

function Window.Dragging() return dragging end

function Window:UpdateTabs()
    if not tabBar then return end
    local x = PAD
    local used = {}
    for _, tab in ipairs(tabs) do
        local button = TabButton(tab.id)
        used[button] = true
        button.text:SetText(tab.name)
        local selected = tab.id == active
        if selected then
            button.text:SetTextColor(1, 0.82, 0)
        elseif unread[tab.id] then
            button.text:SetTextColor(1, 1, 1)
        else
            button.text:SetTextColor(0.62, 0.58, 0.5)
        end
        button.line:SetShown(selected)
        local width = math.ceil(button.text:GetStringWidth()) + 16
        button:SetWidth(width)
        button.w = width
        -- A tab that just appeared, or whose place changed while nothing is
        -- being dragged, goes straight there; while dragging, they slide.
        local fresh = not button:IsShown() or button.x == nil
        button.targetX = x
        if button ~= dragging and (fresh or not dragging and not settling) then
            button.x = x
            PlaceTab(button)
        end
        button:Show()
        x = x + width
    end
    for _, button in ipairs(tabButtons) do
        if not used[button] then button:Hide(); button.x = nil end
    end
    if self.plus then
        self.plus:ClearAllPoints()
        self.plus:SetPoint("TOPLEFT", tabBar, "TOPLEFT", x + 2, 0)
    end
end

-- A tab change from the game (renamed, closed) settles before it's read.
local tabsQueued
function Window:QueueTabs()
    if tabsQueued then return end
    tabsQueued = true
    C_Timer.After(0, function()
        tabsQueued = false
        Window:RefreshTabs()
    end)
end

-- The game's tabs, in the order you dragged them to; new ones at the end.
local function Ordered(list)
    local order, rank = host:Get("tabOrder"), {}
    if type(order) == "table" then
        for i, id in ipairs(order) do rank[id] = i end
    end
    for i, tab in ipairs(list) do tab.rank = rank[tab.id] or (1000 + i) end
    table.sort(list, function(a, b) return a.rank < b.rank end)
    return list
end

function Window:RefreshTabs()
    if dragging then return end
    tabs = Ordered(Capture.Tabs())
    -- A window just opened with the + tab: shown, and starting empty (the
    -- game clears it; chat kept from a window that used its place before
    -- is dropped too).
    local before = Capture.waitingFor
    if before and GetTime() > before.until_ then before, Capture.waitingFor = nil, nil end
    if before then
        for _, tab in ipairs(tabs) do
            if not before[tab.id] and not tab.frame.isTemporary then
                Capture.waitingFor = nil
                buffers[tab.id] = {}
                History.Forget(tab.id)
                active, offset, missed = tab.id, 0, 0
                self:Render()
                break
            end
        end
    end
    local found = false
    for _, tab in ipairs(tabs) do if tab.id == active then found = true end end
    if not found and tabs[1] then active = tabs[1].id end
    self:UpdateTabs()
end

function Window:Select(id)
    active = id
    unread[id] = nil
    offset, missed = 0, 0
    self:UpdateTabs()
    self:Render()
end

function Window.Active() return active end
function Window.TabList() return tabs end
function Window.TabButtons() return tabButtons end

---------------------------------------------------------------------------
-- The frame and its looks
---------------------------------------------------------------------------

-- Where the bar under the title sits in each top-edge art, as a share of
-- the art's height, plus its height on screen:
--   Camelot's gold art: sheet rows 203-393 of 512; the bar is rows 274-290
--   the game's gray art: sheet rows 1-151 of 256; the bar is rows 66-86
-- The game reports the edge's rows either within the whole sheet or, for
-- an edge that tiles, as 0 to 1 within the piece itself. Within the
-- sheet, the art is known by how much of it the edge covers; within the
-- piece, by its file.
local DIVIDER_CUTS = {
    { file = 8069118, share = 190 / 512, from = 71 / 190, to = 87 / 190, height = 8 },
    { file = 2406987, share = 150 / 256, from = 65 / 150, to = 85 / 150, height = 10 },
}

function Window.CutDivider(texture, edge)
    local _, top, bottom, cut
    if edge then _, top, _, bottom = edge:GetTexCoord() end
    local atlas = edge and edge.GetAtlas and edge:GetAtlas()
    local file = edge and (edge:GetTextureFileID() or edge:GetTexture())
    if top and bottom then
        local whole = math.abs((bottom - top) - 1) < 0.001
        for _, c in ipairs(DIVIDER_CUTS) do
            if (whole and file == c.file) or (not whole and math.abs((bottom - top) - c.share) < 0.02) then cut = c end
        end
    end
    if not cut or not (atlas or file) then
        texture:SetColorTexture(Skin.ACCENT[1], Skin.ACCENT[2], Skin.ACCENT[3], 0.8)
        texture:SetHeight(2)
        return
    end
    if atlas then texture:SetAtlas(atlas) else texture:SetTexture(file) end
    -- The edge tiles across, so only its rows are taken; the art spans its
    -- sheet's full width.
    texture:SetTexCoord(0, 1, top + (bottom - top) * cut.from, top + (bottom - top) * cut.to)
    texture:SetHeight(cut.height)
end

-- Dresses any BazChat frame (the window, a whisper window) in a look.
-- Each look's art is made once, then shown or hidden.
function Window.Dress(target, look, alpha)
    if target.copper then target.copper:SetShown(look == "copper") end
    if target.game then target.game:SetShown(look == "game") end
    if look == "copper" then
        target.copper = target.copper or Skin.CreateBorder(target, { fillAlpha = alpha })
        target.copper:Show()
        target.copper:SetLook(1, alpha)
    elseif look == "game" then
        if not target.game then
            local game = CreateFrame("Frame", nil, target, "NineSlicePanelTemplate")
            game:SetAllPoints(target)
            game:SetFrameLevel(target:GetFrameLevel())
            if NineSliceUtil and NineSliceUtil.ApplyLayoutByName then
                NineSliceUtil.ApplyLayoutByName(game, "ButtonFrameTemplateNoPortrait")
            end
            game.bg = game:CreateTexture(nil, "BACKGROUND", nil, -6)
            game.bg:SetPoint("TOPLEFT", 4, -4)
            game.bg:SetPoint("BOTTOMRIGHT", -4, 4)
            game.bg:SetColorTexture(0.06, 0.06, 0.07, 1)
            target.game = game
        end
        target.game:Show()
        target.game.bg:SetAlpha(alpha)
    end
    target.minimalBg = target.minimalBg or target:CreateTexture(nil, "BACKGROUND", nil, -7)
    target.minimalBg:SetAllPoints(target)
    target.minimalBg:SetColorTexture(0, 0, 0, 1)
    target.minimalBg:SetShown(look == "minimal")
end

-- Copper border: the slim copper edge and dark glass of the other Baz
-- addons. Game frame: the game's own panel. Minimal: no frame at all; the
-- tabs and a light background show while you point at chat.
function Window:ApplyLook()
    if not frame then return end
    local look = host:Get("look")
    Window.Dress(frame, look, tonumber(host:Get("bgOpacity")) or 0.75)
    if frame.game and not frame.game.divider then
        -- The divider above the input area: the bar under the frame's
        -- title bar, cut from the frame's own top-edge art, so it is
        -- the same Camelot gold as the frame.
        -- Drawn under the frame's sides, so the sides cap its ends.
        local divider = frame.game:CreateTexture(nil, "ARTWORK")
        Window.CutDivider(divider, frame.game.TopEdge)
        divider:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 10, INPUT_HEIGHT + 2)
        divider:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, INPUT_HEIGHT + 2)
        frame.game.divider = divider
    end
    for box in pairs(styled) do self:PlaceInput(box) end
    -- Locked, the grip is gone and Copy takes its place in the corner.
    local locked = host:Get("locked")
    if grip then grip:EnableMouse(not locked) end
    if frame.copyButton then
        frame.copyButton:ClearAllPoints()
        frame.copyButton:SetPoint("TOPRIGHT", tabBar, "TOPRIGHT", locked and -PAD or -PAD - 16, 0)
    end
    self:UpdateFade()
end

-- Fading: with "Fade when not in use" on, or in the minimal look, the
-- frame, tabs and background fade away while you're not pointing at chat,
-- and back in when you are. Typing doesn't bring them back. The messages never fade. Fading
-- in is quick; fading out waits a moment, then goes slowly.
local FADE_IN, FADE_OUT, FADE_WAIT = 0.15, 0.6, 1
local fadeLevel, idleFor = 1, 0

local function Fades()
    return host:Get("look") == "minimal" or host:Get("fade")
end

local function Typing()
    for box in pairs(styled) do
        if box:HasFocus() then return true end
    end
    return false
end

-- Only pointing at chat brings the frame back: typing leaves it as it is.
-- Other frames that count as chat for fading, such as the whisper tabs.
local awakeFrames = {}
function Window.AddAwake(other) awakeFrames[#awakeFrames + 1] = other end

function Window.Awake()
    if not Fades() or frame:IsMouseOver() then return true end
    for _, other in ipairs(awakeFrames) do
        if other:IsVisible() and other:IsMouseOver() then return true end
    end
    return false
end

function Window.FadeLevel() return fadeLevel end

-- Moves the fade a step: elapsed seconds since the last step, or nil to
-- jump straight to where it's heading.
function Window:UpdateFade(elapsed)
    if not frame then return end
    local awake = Window.Awake()
    idleFor = awake and 0 or idleFor + (elapsed or FADE_WAIT)
    local target = (awake or idleFor < FADE_WAIT) and 1 or 0
    if not elapsed then
        fadeLevel = target
    elseif fadeLevel < target then
        fadeLevel = math.min(target, fadeLevel + elapsed / FADE_IN)
    elseif fadeLevel > target then
        fadeLevel = math.max(target, fadeLevel - elapsed / FADE_OUT)
    end
    local minimal = host:Get("look") == "minimal"
    tabBar:SetAlpha(fadeLevel)
    if frame.copper then frame.copper:SetAlpha(fadeLevel) end
    if frame.game then frame.game:SetAlpha(fadeLevel) end
    if frame.minimalBg then frame.minimalBg:SetAlpha(minimal and fadeLevel * (tonumber(host:Get("bgOpacity")) or 0.75) * 0.6 or 0) end
    for _, style in pairs(styled) do
        style.strip:SetAlpha(fadeLevel)
        style.line:SetAlpha(fadeLevel)
    end
    if grip then grip:SetAlpha(not host:Get("locked") and fadeLevel or 0) end
    self:FadeMessages(elapsed)
end

-- Fade old messages: each fades over a few seconds once it's older than
-- "Fade after". Pointing at chat, typing or scrolling up brings them all
-- back, fading in and out with the frame.
local MESSAGE_FADE = 3
local reveal, revealIdle = 0, FADE_WAIT

function Window.MessageAlpha(entry, nowTime)
    if not host:Get("fadeMessages") then return 1 end
    local own = 0
    if entry.seen then
        local age = (nowTime or GetTime()) - entry.seen - (tonumber(host:Get("fadeAfter")) or 60)
        own = math.max(0, math.min(1, 1 - age / MESSAGE_FADE))
    end
    return math.max(own, reveal)
end

function Window:FadeMessages(elapsed)
    -- The same moment's wait as the frame before fading out, so the two
    -- go together.
    local shown = frame:IsMouseOver() or Typing() or offset > 0
    revealIdle = shown and 0 or revealIdle + (elapsed or FADE_WAIT)
    local wanted = (shown or revealIdle < FADE_WAIT) and 1 or 0
    if not elapsed then
        reveal = wanted
    elseif reveal < wanted then
        reveal = math.min(wanted, reveal + elapsed / FADE_IN)
    elseif reveal > wanted then
        reveal = math.max(wanted, reveal - elapsed / FADE_OUT)
    end
    local nowTime = GetTime()
    for i = 1, self.shownRows or 0 do
        local row = rows[i]
        if row and row.entry then
            local alpha = Window.MessageAlpha(row.entry, nowTime)
            row.text:SetAlpha(alpha)
            row.time:SetAlpha(alpha)
        end
    end
end

-- Typed lines come back with Up and Down, without holding Alt, and are
-- kept across reloads: the last RECALL lines, in list, a table kept in
-- saved variables. The game adds each line it sends to the box's history;
-- BazChat copies it into the list as it does, and walks the list itself
-- (its own step runs after the game's, so it has the last word). Arrows
-- reach the box only out of the game's Alt mode, which is set again each
-- time the box takes focus.
local RECALL = 50
local function Recall(box, key)
    local list = box.bazRecall
    if not list or #list == 0 then return end
    -- The game's name suggestions have the arrows while they're up.
    local suggest = AutoCompleteBox
    if suggest and suggest:IsShown() and suggest.parent == box then return end
    local at = box.bazRecallAt
    if key == "UP" then
        if not at then box.bazDraft = box:GetText() end
        at = math.max(1, (at or #list + 1) - 1)
    elseif key == "DOWN" then
        if not at then return end
        at = at + 1
        if at > #list then at = nil end
    else
        return
    end
    box.bazRecallAt = at
    local text = at and list[at] or box.bazDraft or ""
    box:SetText(text)
    box:SetCursorPosition(#text)
end

-- Dedicated whisper inputs only use our own list. A second copy in the
-- native edit box can outlive a conversation on clients without ClearHistory.
function Window.RememberLine(box, text)
    box.bazRecallAt, box.bazDraft = nil, nil
    local kept = box.bazRecall
    if box.bazReplaying or not kept or type(text) ~= "string" or Format.IsSecret(text) or text == "" then return end
    if kept[#kept] ~= text then kept[#kept + 1] = text end
    while #kept > RECALL do table.remove(kept, 1) end
end

function Window.Remember(box, list, private)
    if not box or type(list) ~= "table" then return end
    if box.SetAltArrowKeyMode then box:SetAltArrowKeyMode(false) end
    if not private and box.SetHistoryLines then box:SetHistoryLines(RECALL) end
    box.bazRecall = list
    if box.bazRecallHooked then return end
    box.bazRecallHooked = true
    if not private then hooksecurefunc(box, "AddHistoryLine", Window.RememberLine) end
    box:HookScript("OnArrowPressed", Recall)
    box:HookScript("OnEditFocusGained", function(self)
        if self.SetAltArrowKeyMode then self:SetAltArrowKeyMode(false) end
    end)
    box:HookScript("OnEditFocusLost", function(self) self.bazRecallAt, self.bazDraft = nil, nil end)
    if private then return end
    box.bazReplaying = true
    for _, text in ipairs(list) do box:AddHistoryLine(text) end
    box.bazReplaying = nil
end

-- What was typed in the chat window's input box.
function Window.Typed()
    local list = host:Get("typed")
    if type(list) ~= "table" then
        list = {}
        host:Set("typed", list)
    end
    return list
end

-- The input box's look. The game's box art is made invisible in every
-- look (alpha, so the game showing its focus art again changes nothing):
--   copper   a dark strip with a copper line along its top that brightens
--            while you type
--   game     no box of its own: the text sits on the window's background
--   minimal  nothing at rest, a faint strip while you type
local GAME_ART = { "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight" }
local COPPER, COPPER_LIT = Skin.ACCENT, Skin.ACCENT_LIT

function Window:StyleInput(box)
    local style = styled[box]
    if not style then
        style = {}
        style.strip = box:CreateTexture(nil, "BACKGROUND", nil, -2)
        style.strip:SetPoint("TOPLEFT", box, "TOPLEFT", 6, -5)
        style.strip:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -6, 5)
        style.line = box:CreateTexture(nil, "BORDER", nil, 2)
        style.line:SetHeight(1)
        style.line:SetPoint("BOTTOMLEFT", style.strip, "TOPLEFT", 0, 0)
        style.line:SetPoint("BOTTOMRIGHT", style.strip, "TOPRIGHT", 0, 0)
        styled[box] = style
        box:HookScript("OnEditFocusGained", function(self) Window:StyleInput(self) end)
        box:HookScript("OnEditFocusLost", function(self) Window:StyleInput(self) end)
    end
    local look = host:Get("look")
    local focused = box:HasFocus()
    -- Again each time: the game sets the box's font from its own chat
    -- settings when they change.
    StyleBoxFont(box)
    local name = box:GetName() or ""
    for _, part in ipairs(GAME_ART) do
        local art = _G[name .. part]
        if art then art:SetAlpha(0) end
    end
    local fill = Skin.FILL
    if look == "copper" then
        style.strip:SetColorTexture(fill[1] * 2, fill[2] * 2, fill[3] * 2, focused and 0.9 or 0.6)
        local c = focused and COPPER_LIT or COPPER
        style.line:SetColorTexture(c[1], c[2], c[3], 1)
        style.strip:Show(); style.line:Show()
    elseif look == "minimal" then
        style.strip:SetColorTexture(0, 0, 0, 0.5)
        style.strip:SetShown(focused); style.line:Hide()
    else
        style.strip:Hide(); style.line:Hide()
    end
end

-- Puts one of the game's input boxes across the bottom of the window.
function Window:PlaceInput(box)
    if not frame then return end
    self:StyleInput(box)
    -- Centered in the space between the divider and the frame's bottom
    -- edge, which in the game frame is thicker than the divider is tall.
    -- Measured in the game look: lifted 4, the capitals sat about 2 above
    -- the middle of the dark space (the text is centered on the box by
    -- its full line, descenders included), so it's lifted 2.
    local lift = host:Get("look") == "game" and 2 or 0
    box:ClearAllPoints()
    box:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 2, lift)
    box:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, lift)
    box:SetHeight(INPUT_HEIGHT + 6)
end

function Window:Layout()
    if not frame then return end
    self:Measure()
    local count = tonumber(host:Get("lines")) or 12
    frame:SetSize(tonumber(host:Get("width")) or 440, Window.HeightFor(count))
    -- The game frame's side is thick. With times shown, they stand off it
    -- by the room their column leaves; with none, the messages are moved
    -- in to start about where the times did.
    local left = PAD
    if host:Get("look") == "game" and timeWidth == 0 then left = PAD + 6 end
    lines:ClearAllPoints()
    lines:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -(TAB_HEIGHT + PAD))
    lines:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -PAD, -(TAB_HEIGHT + PAD))
    lines:SetHeight(count * lineHeight)
    self:UpdateTabs()
    self:Render()
end

local function SavePosition()
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    host:Set("position", { point = point, relativePoint = relativePoint, x = x, y = y })
end

local function Place()
    local pos = host:Get("position")
    frame:ClearAllPoints()
    if pos and pos.point then
        frame:SetPoint(pos.point, UIParent, pos.relativePoint or pos.point, pos.x or 0, pos.y or 0)
    else
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 32, 120)
    end
end

-- The grip in the top-right corner: the window grows up and to the right
-- from its bottom-left corner, which stays where it is, so the input line
-- doesn't move. Width follows the mouse; height snaps to whole lines.
local function BuildGrip()
    grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -3, -3)
    grip:SetFrameLevel(tabBar:GetFrameLevel() + 5)
    -- The game's grip points down and right; flipped, it points up.
    for _, set in ipairs({ "SetNormalTexture", "SetHighlightTexture", "SetPushedTexture" }) do
        local state = set == "SetNormalTexture" and "Up" or set == "SetHighlightTexture" and "Highlight" or "Down"
        grip[set](grip, "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-" .. state)
    end
    for _, art in ipairs({ grip:GetNormalTexture(), grip:GetHighlightTexture(), grip:GetPushedTexture() }) do
        art:SetTexCoord(0, 1, 1, 0)
    end
    grip:SetScript("OnMouseDown", function(self)
        if host:Get("locked") then return end
        -- Hold the bottom-left corner still while the size changes.
        local left, bottom = frame:GetLeft(), frame:GetBottom()
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
        local scale = frame:GetEffectiveScale()
        local x, y = GetCursorPosition()
        self.start = { x = x / scale, y = y / scale, w = frame:GetWidth(), h = frame:GetHeight() }
        self:SetScript("OnUpdate", function(g)
            local cx, cy = GetCursorPosition()
            cx, cy = cx / scale, cy / scale
            local width = math.max(240, math.min(1000, g.start.w + (cx - g.start.x)))
            local count = Window.LinesFor(g.start.h + (cy - g.start.y))
            g.width, g.count = math.floor(width / 10 + 0.5) * 10, count
            frame:SetSize(g.width, Window.HeightFor(count))
            lines:SetHeight(count * lineHeight)
            Window.dragLines = count
            Window:Render()
        end)
    end)
    grip:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        Window.dragLines = nil
        if self.start then
            self.start = nil
            SavePosition()
        end
        if self.count then
            host:Set("width", self.width)
            host:Set("lines", self.count)
            self.count = nil
        end
    end)
end

function Window:Build()
    if frame then return frame end
    frame = CreateFrame("Frame", "BazChatFrame", UIParent)
    frame:SetFrameStrata("LOW")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)

    tabBar = CreateFrame("Frame", nil, frame)
    tabBar:SetPoint("TOPLEFT", 0, 0)
    tabBar:SetPoint("TOPRIGHT", 0, 0)
    tabBar:SetHeight(TAB_HEIGHT)
    tabBar:EnableMouse(true)
    tabBar:RegisterForDrag("LeftButton")
    tabBar:SetScript("OnDragStart", function() if not host:Get("locked") then frame:StartMoving() end end)
    tabBar:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); SavePosition() end)
    tabBar:SetScript("OnUpdate", function(_, elapsed) Window:SlideTabs(elapsed) end)

    -- Copy, at the right end of the tabs.
    local copy = CreateFrame("Button", nil, tabBar)
    copy:SetHeight(TAB_HEIGHT)
    copy.text = copy:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    copy.text:SetPoint("CENTER", 0, 1)
    copy.text:SetText("Copy")
    copy.text:SetTextColor(0.62, 0.58, 0.5)
    copy:SetWidth(math.ceil(copy.text:GetStringWidth()) + 16)
    copy:SetPoint("TOPRIGHT", tabBar, "TOPRIGHT", -PAD - 16, 0)
    copy:SetScript("OnClick", function() host.Copy:Open() end)
    copy:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 0.82, 0) end)
    copy:SetScript("OnLeave", function(self) self.text:SetTextColor(0.62, 0.58, 0.5) end)
    frame.copyButton = copy
    BuildGrip()

    -- + after the last tab: a new chat window, named first.
    local plus = CreateFrame("Button", nil, tabBar)
    plus:SetSize(22, TAB_HEIGHT)
    plus.text = plus:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    plus.text:SetPoint("CENTER", 0, 1)
    plus.text:SetText("+")
    plus.text:SetTextColor(0.62, 0.58, 0.5)
    plus:SetScript("OnClick", function() Capture.NewWindow() end)
    plus:SetScript("OnEnter", function(self)
        self.text:SetTextColor(1, 0.82, 0)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("New tab", 1, 1, 1)
        GameTooltip:AddLine("Right-click a tab to choose what it shows, rename it or close it.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    plus:SetScript("OnLeave", function(self)
        self.text:SetTextColor(0.62, 0.58, 0.5)
        GameTooltip:Hide()
    end)
    Window.plus = plus

    lines = CreateFrame("Frame", nil, frame)
    lines:SetClipsChildren(true)
    lines:EnableMouse(true)
    lines:EnableMouseWheel(true)
    lines:SetHyperlinksEnabled(true)
    lines:SetScript("OnMouseWheel", function(_, delta) Window:Scroll(delta) end)
    lines:SetScript("OnHyperlinkClick", function(_, link, text, mouse)
        SetItemRef(link, text, mouse, DEFAULT_CHAT_FRAME)
    end)
    lines:SetScript("OnHyperlinkEnter", function(self, link)
        local kind = link:match("^(%a+):")
        if kind == "item" or kind == "spell" or kind == "achievement" or kind == "quest" or kind == "currency" then
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then GameTooltip:Show() else GameTooltip:Hide() end
        end
    end)
    lines:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)

    -- Back to the newest messages, shown while scrolled up: the game's
    -- small drop-down button, with how many messages came in meanwhile.
    newer = CreateFrame("Button", nil, frame)
    newer:SetSize(20, 20)
    newer:SetFrameLevel(lines:GetFrameLevel() + 5)
    newer:SetPoint("BOTTOMRIGHT", lines, "BOTTOMRIGHT", 0, 0)
    newer:SetNormalAtlas("common-dropdown-a-button")
    newer:SetHighlightAtlas("common-dropdown-a-button-hover")
    newer:SetPushedAtlas("common-dropdown-a-button-pressed")
    newer.count = newer:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    newer.count:SetPoint("RIGHT", newer, "LEFT", -4, 0)
    newer:SetScript("OnClick", function() Window:ScrollToNewest() end)
    newer:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Jump to the newest messages", 1, 1, 1)
        GameTooltip:Show()
    end)
    newer:SetScript("OnLeave", function() GameTooltip:Hide() end)
    newer:Hide()

    frame:SetScript("OnUpdate", function(_, elapsed) Window:UpdateFade(elapsed) end)

    Place()
    self:ApplyLook()
    self:Layout()
    return frame
end

function Window:Frame() return frame end
function Window:Lines() return lines end
function Window:Rows() return rows end
function Window.Styled(box) return styled[box] end

---------------------------------------------------------------------------
-- Starting up
---------------------------------------------------------------------------

function Window:Start()
    if not host:Get("enabled") then return end
    self:Build()
    -- What was kept from last time comes first.
    for _, frameRef in ipairs(Capture.Frames()) do
        local id = frameRef:GetID()
        for _, saved in ipairs(History.Get(id)) do
            local list = Buffer(id)
            list[#list + 1] = { t = saved.t, text = saved.text, r = saved.r or 1, g = saved.g or 1, b = saved.b or 1 }
        end
    end
    Capture.Start(frame, function(id, text, r, g, b) Window:Add(id, text, r, g, b) end)
    self:RefreshTabs()
    self:Layout()
end

StaticPopupDialogs["BAZCHAT_RELOAD"] = {
    text = "BazChat switches on or off after a reload.",
    button1 = "Reload now", button2 = "Later",
    OnAccept = function() ReloadUI() end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
}

local LAYOUT = { look = true, lineSpacing = true, lines = true, width = true, fontFace = true, fontSize = true, timestamps = true }
host:OnSettingChanged(function(key)
    if key == "enabled" then
        if not host:Get("enabled") then Capture.RestoreTimestamps() end
        StaticPopup_Show("BAZCHAT_RELOAD")
        return
    end
    if not frame then return end
    if key == "look" or key == "bgOpacity" or key == "locked" or key == "fade" or key == "*" then Window:ApplyLook() end
    if LAYOUT[key] or key == "shortChannels" or key == "*" then Window:Layout() end
    if key == "fontFace" or key == "fontSize" or key == "*" then
        for box in pairs(styled) do Window:StyleInput(box) end
    end
    if key == "position" and not host:Get("position") then Place() end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("UPDATE_CHAT_WINDOWS")
events:RegisterEvent("UPDATE_FLOATING_CHAT_WINDOWS")
events:SetScript("OnEvent", function() if frame then Window:RefreshTabs() end end)

host:OnInitialize(function() Window:Start() end)
