-- Test-only stand-in for the game client: enough of the widget API and
-- globals for BazChat to load, initialize and draw its window.
local frames, timers = {}, {}
TestFrames, TestTimers = frames, timers
local now = 0
function GetTime() return now end
function TestAdvance(seconds)
    local step = 1 / 60
    local t = 0
    while t < seconds do
        now = now + step
        t = t + step
        for i = #timers, 1, -1 do
            local timer = timers[i]
            if not timer.canceled and now >= timer.at then
                table.remove(timers, i)
                timer.fn()
            elseif timer.canceled then
                table.remove(timers, i)
            end
        end
        for _, frame in ipairs(frames) do
            local update = frame.scripts.OnUpdate
            if update and frame:IsVisible() then update(frame, step) end
        end
    end
end

local Object = {}
Object.__index = function(self, key)
    local method = rawget(Object, key)
    if method then return method end
    -- Any other widget method (CamelCase): accept and do nothing. Plain
    -- fields stay nil, as on a real frame.
    if type(key) == "string" and key:match("^%u") then return function() end end
end

local function New(kind, parent)
    local obj = setmetatable({ kind = kind, scripts = {}, shown = true, parent = parent, points = {} }, Object)
    return obj
end

function Object:SetScript(name, fn) self.scripts[name] = fn end
function Object:GetScript(name) return self.scripts[name] end
function Object:HookScript(name, fn)
    local old = self.scripts[name]
    self.scripts[name] = function(...) if old then old(...) end fn(...) end
end
function Object:Show() self.shown = true end
function Object:Hide() self.shown = false end
function Object:SetShown(v) self.shown = not not v end
function Object:IsShown() return self.shown end
function Object:IsVisible()
    local f = self
    while f do if not f.shown then return false end f = f.parent end
    return true
end
function Object:SetSize(w, h) self.w, self.h = w, h end
function Object:SetWidth(w) assert(type(w) == "number" and w == w, "bad width") self.w = w end
function Object:SetHeight(h) self.h = h end
function Object:GetWidth() return self.w or 300 end
function Object:GetHeight() return self.h or 50 end
function Object:GetCenter() return 200, 400 end
function Object:GetLeft() return 0 end
function Object:SetPoint(...)
    local a = { ... }
    for i = 2, 5 do
        if type(a[i]) == "number" then assert(a[i] == a[i], "NaN point offset") end
    end
    self.points[#self.points + 1] = a
end
function Object:ClearAllPoints() self.points = {} end
function Object:GetPoint(i) local p = self.points[i or 1]; if p then return p[1], p[2], p[3] or p[1], p[4] or 0, p[5] or 0 end end
function Object:GetNumPoints() return #self.points end
function Object:SetAlpha(a) assert(type(a) == "number" and a == a, "bad alpha") self.alpha = a end
function Object:GetAlpha() return self.alpha or 1 end
function Object:SetScale(s) assert(type(s) == "number" and s > 0, "bad scale " .. tostring(s)) self.scale = s end
function Object:GetScale() return self.scale or 1 end
function Object:GetEffectiveScale() return 1 end
function Object:GetFrameLevel() return 1 end
function Object:GetParent() return self.parent end
function Object:GetName() return self.name end
function Object:GetObjectType() return self.kind end
function Object:SetText(t) self.text = t end
function Object:GetText() return self.text end
function Object:GetStringWidth() return #(self.text or "") * 6 end
function Object:GetStringHeight() return 12 end
function Object:SetFont(file, size, flags)
    assert(type(size) == "number" and size > 0, "bad font size")
    self.font = { file, size, flags }
    return true
end
function Object:GetFont() local f = self.font or { "Fonts\\FRIZQT__.TTF", 12, "" } return f[1], f[2], f[3] end
function Object:GetBackdrop() return nil end
function Object:SetTexture(t) self.texture = t end
function Object:GetTexture() return self.texture end
function Object:IsMouseOver() return false end
function Object:IsPaused() return self.paused end
function Object:IsPlaying() return self.playing end
function Object:Play() self.playing = true; self.paused = false end
function Object:Stop() self.playing = false; self.paused = false end
function Object:Pause() self.paused = true end
function Object:IsOwned(owner) return self.owner == owner end
function Object:SetOwner(owner) self.owner = owner end
function Object:RegisterEvent(event) self.events = self.events or {}; self.events[event] = true end
function Object:UnregisterEvent(event) if self.events then self.events[event] = nil end end
function Object:CreateTexture() return New("Texture", self) end
function Object:CreateMaskTexture() return New("Texture", self) end
function Object:CreateFontString() return New("FontString", self) end
function Object:CreateMaskTexture() return New("MaskTexture", self) end
function Object:CreateAnimationGroup() return New("AnimationGroup", self) end
function Object:CreateAnimation(kind) local a = New(kind or "Animation", self); a.SetScaleFrom = function() end; return a end
function Object:GetRegions() end
function Object:GetChildren() end

function CreateFrame(kind, name, parent, template)
    local frame = New(kind or "Frame", parent)
    frame.name = name
    if name then _G[name] = frame end
    -- The game's tab templates bring their art and label.
    if template and template:find("TabButtonTemplate") then
        for _, key in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive" }) do
            frame[key] = New("Texture", frame)
        end
        frame.Text = New("FontString", frame)
        frame.SetText = function(self, text) self.Text:SetText(text) end
    end
    frames[#frames + 1] = frame
    return frame
end
function PanelTemplates_TabResize(tab) tab:SetWidth(80) end
function CreateFont(name) local f = New("Font"); if name then _G[name] = f end return f end
function TestFire(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events and frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
    end
end

UIParent = CreateFrame("Frame", "UIParent")
UIParent.w, UIParent.h = 1920, 1080
Minimap = CreateFrame("Frame", "Minimap")
GameTooltip = CreateFrame("GameTooltip", "GameTooltip")
GameFontNormal, GameFontHighlightSmall = CreateFont("GameFontNormal"), CreateFont("GameFontHighlightSmall")
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"

C_Timer = {}
function C_Timer.After(delay, fn) timers[#timers + 1] = { at = now + delay, fn = fn } end
function C_Timer.NewTimer(delay, fn)
    local timer = { at = now + delay, fn = fn }
    function timer:Cancel() self.canceled = true end
    timers[#timers + 1] = timer
    return timer
end
function C_Timer.NewTicker(delay, fn) return C_Timer.NewTimer(delay, fn) end

C_AddOns = { GetAddOnMetadata = function(_, field) return field == "Version" and "001" or nil end, IsAddOnLoaded = function() return false end }
function IsLoggedIn() return true end
function GetLocale() return "enUS" end
function InCombatLockdown() return TestCombat end
function UnitAffectingCombat() return TestCombat end
TestMoney = 100000
function GetMoney() return TestMoney end
function IsModifiedClick() return false end
function hooksecurefunc() end
function issecretvalue() return false end
function Ambiguate(name) return (name:gsub("%-.*", "")) end
function GetPlayerInfoByGUID() return "Mage", "MAGE" end
function PlaySound(kit) TestSoundsPlayed = (TestSoundsPlayed or 0) + 1 end
function PlaySoundFile() end
function GetCursorPosition() return 0, 0 end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function CopyTable(t) local r = {} for k, v in pairs(t) do r[k] = type(v) == "table" and CopyTable(v) or v end return r end
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end
math.atan2 = math.atan2 or math.atan
SlashCmdList = {}
UISpecialFrames = {}
SOUNDKIT = { UI_EPICLOOT_TOAST = 1, UI_LEGENDARY_LOOT_TOAST = 2, LOOT_WINDOW_COIN_SOUND = 3, RAID_WARNING = 4, READY_CHECK = 5 }
ITEM_QUALITY_COLORS = {}
for q, c in pairs({ [0] = { .6, .6, .6 }, { 1, 1, 1 }, { .1, 1, 0 }, { 0, .4, .9 }, { .6, .2, .9 }, { 1, .5, 0 } }) do
    ITEM_QUALITY_COLORS[q] = { r = c[1], g = c[2], b = c[3] }
end
RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
C_Texture = { GetAtlasInfo = function(name) return name:find("loottoast") and {} or nil end }
-- Blizzard settings panel, enough for the shared library to register pages.
local function Category(name) return { name = name, GetID = function() return name end, SetName = function() end } end
Settings = {
    RegisterCanvasLayoutCategory = function(_, name) return Category(name) end,
    RegisterCanvasLayoutSubcategory = function(_, _, name) return Category(name) end,
    RegisterVerticalLayoutCategory = function(name) return Category(name) end,
    RegisterAddOnCategory = function() end,
    OpenToCategory = function() end,
}

---------------------------------------------------------------------------
-- Chat, for BazChat
---------------------------------------------------------------------------

-- Real hooks: BazChat hooks the chat windows' AddMessage and SetAlpha.
function hooksecurefunc(target, name, fn)
    if type(target) == "string" then target, name, fn = _G, target, name end
    local original = target[name]
    target[name] = function(...)
        local a, b, c, d, e = original(...)
        fn(...)
        return a, b, c, d, e
    end
end

function Object:Show()
    local was = self.shown
    self.shown = true
    if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Object:SetParent(parent) self.parent = parent end
function Object:GetParent() return self.parent end
function Object:SetID(id) self.id = id end
function Object:GetID() return self.id end
function Object:SetAtlas(atlas) self.atlas = atlas end
function Object:SetNormalAtlas(atlas) self.normalAtlas = atlas end
function Object:StartMoving() self.moving = true end
function Object:StopMovingOrSizing() self.moving = nil end
function Object:IsMouseOver() return TestMouseOver end
function Object:HasFocus() return self.focus end
function Object:SetFocus() self.focus = true end
-- Track native edit-box history separately from the addon's recall list.
function Object:AddHistoryLine(text)
    self.nativeHistory = self.nativeHistory or {}
    self.nativeHistory[#self.nativeHistory + 1] = text
end
function Object:ClearHistory() self.nativeHistory = {} end
function Object:SetHistoryLines(n) if n == 0 then self.nativeHistory = {} end end
function Object:ClearFocus()
    self.focus = false
    if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
end
function Object:HighlightText() self.highlighted = true end
function Object:SetMaxLines(n) self.maxLines = n end
function Object:SetSpacing(s) self.spacing = s end
function Object:SetHyperlinksEnabled(on) self.hyperlinks = on end
function Object:SetClipsChildren(on) self.clips = on end
-- Text wraps at its width: about 6 pixels a letter, 14 pixels a line.
-- Like the game, a height set on the text cuts it off to fit, and the
-- cut-off text is what gets measured.
function Object:GetStringHeight()
    local text, gap = self.text or "", self.spacing or 0
    local count = 1
    if self.width and self.width > 0 and self.maxLines ~= 1 then
        count = math.max(1, math.ceil(#text * 6 / self.width))
    end
    local height = count * 14 + (count - 1) * gap
    if self.h and self.h > 0 then
        local fit = math.max(1, math.floor((self.h + gap) / (14 + gap)))
        height = math.min(height, fit * 14 + (fit - 1) * gap)
    end
    return height
end
local realSetWidth = Object.SetWidth
function Object:SetWidth(w) self.width = w; if realSetWidth then return realSetWidth(self, w) end end
function Object:GetWidth() return self.width or 400 end
function Object:SetSize(w, h) self.w, self.h, self.width = w, h, w end
function Object:SetVerticalScroll() end
function Object:GetVerticalScrollRange() return 0 end
function Object:SetScrollChild() end
function Object:SetMultiLine() end
function Object:SetAutoFocus() end
function Object:SetFontObject() end
function GetCursorPosition() return TestCursorX or 0, TestCursorY or 0 end
function Object:GetEffectiveScale() return 1 end

ChatFontNormal = { GetFont = function() return "Fonts\\ARIALN.TTF", 13 end }
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
-- The game frame's top edge is Camelot's gold art: sheet rows 203-393 of 512.
NineSliceUtil = { ApplyLayoutByName = function(f, name)
    f.layout = name
    f.TopLeftCorner, f.TopRightCorner = f:CreateTexture(), f:CreateTexture()
    f.TopEdge = f:CreateTexture()
    f.TopEdge.GetTextureFileID = function() return 8069118 end
    f.TopEdge.GetAtlas = function() return "_UI-Frame-Metal-EdgeTop" end
    -- What the game reported: rows 0 to 1 within the piece, tiled across.
    f.TopEdge.GetTexCoord = function() return 0, 0, 0, 1, 1.953, 0, 1.953, 1 end
end }
function Object:SetTexCoord(...) self.coords = { ... } end
StaticPopupDialogs = {}
function StaticPopup_Show(which) TestPopup = which end
function ReloadUI() TestReloaded = true end
function SetItemRef(link, text, button) TestItemRef = link end
function IsShiftKeyDown() return TestShift end
UISpecialFrames = UISpecialFrames or {}

-- Two built-in chat windows: General and Combat Log, docked.
TestCVars = { showTimestamps = "%H:%M " }
C_CVar = C_CVar or {}
C_CVar.GetCVar = function(name) return TestCVars[name] end
C_CVar.SetCVar = function(name, value) TestCVars[name] = value end
CHAT_FRAMES = { "ChatFrame1", "ChatFrame2" }
WINDOWS = { [1] = { "General", 1 }, [2] = { "Combat Log", 2 } }
function GetChatWindowInfo(id)
    local w = WINDOWS[id]
    if not w then return nil end
    return w[1], 14, 0, 0, 0, 1, true, false, w[2]
end
for id = 1, 2 do
    local chat = CreateFrame("Frame", "ChatFrame" .. id, UIParent)
    chat:SetID(id)
    function chat:AddMessage(text, r, g, b) self.last = text end
    chat.editBox = CreateFrame("EditBox", "ChatFrame" .. id .. "EditBox", chat)
    chat.editBox.parent = chat
    for _, part in ipairs({ "Left", "Mid", "Right", "FocusLeft", "FocusMid", "FocusRight" }) do
        _G["ChatFrame" .. id .. "EditBox" .. part] = chat.editBox:CreateTexture()
    end
    CreateFrame("Button", "ChatFrame" .. id .. "Tab", UIParent)
end
GeneralDockManager = CreateFrame("Frame", "GeneralDockManager", UIParent)
GeneralDockManagerScrollFrame = CreateFrame("ScrollFrame", "GeneralDockManagerScrollFrame", GeneralDockManager)
function Object:EnableMouse(on) self.mouse = on end
function Object:EnableMouseWheel(on) self.wheel = on end
DEFAULT_CHAT_FRAME = ChatFrame1
function FCF_Tab_OnClick(tab, button) TestTabMenu = { tab = tab, button = button } end
-- Making, renaming and closing windows, as the game's menu and name box do.
function FCF_OpenNewWindow(name)
    local id = #CHAT_FRAMES + 1
    local chat = _G["ChatFrame" .. id] or CreateFrame("Frame", "ChatFrame" .. id, UIParent)
    chat:SetID(id)
    function chat:AddMessage(text) self.last = text end
    chat.editBox = chat.editBox or CreateFrame("EditBox", "ChatFrame" .. id .. "EditBox", chat)
    if not _G["ChatFrame" .. id .. "Tab"] then CreateFrame("Button", "ChatFrame" .. id .. "Tab", UIParent) end
    CHAT_FRAMES[id] = "ChatFrame" .. id
    WINDOWS[id] = { name, id }
    return chat, id
end
function FCF_NewChatWindow() if TestNewName then FCF_OpenNewWindow(TestNewName) end end
function FCF_SetWindowName(frame, name) WINDOWS[frame:GetID()][1] = name end
function FCF_Close(frame) WINDOWS[frame:GetID()] = nil end

date = date or os.date
time = time or os.time

function Object:SetHighlightAtlas(a) self.SetHighlightAtlas = a end

function Object:SetPushedAtlas(a) self.SetPushedAtlas = a end

-- Error reports (BazShared): the game's error handler and build details.
local errorHandler = function() end
function geterrorhandler() return errorHandler end
function seterrorhandler(fn) errorHandler = fn end
function GetBuildInfo() return "1.60.1", "71346", "Dec 1 2026", 16001 end
function debugstack() return "[Interface/AddOns/BazGPS/CompassQuests.lua]:35: in function 'EnableCompassTooltip'" end
function Object:SetToplevel() end
function Object:SetEnabled(on) self.enabled = on end
function Object:SetCursorPosition() end

-- Whispers: the chat filter list, sending, Battle.net friends, links.
TestFilters = {}
ChatFrameUtil = {
    AddMessageEventFilter = function(event, fn) TestFilters[event] = fn end,
    SetLastTellTarget = function(target, kind) TestLastTell = { target, kind } end,
    InsertLink = function() return false end,
}
C_ChatInfo = C_ChatInfo or {}
C_ChatInfo.SendChatMessage = function(...) TestSent = { ... } end
local FRIENDS = { { bnetAccountID = 7, battleTag = "Jaina#1234", accountName = "Jaina" } }
C_BattleNet = C_BattleNet or {}
C_BattleNet.GetAccountInfoByID = function(id) for _, f in ipairs(FRIENDS) do if f.bnetAccountID == id then return f end end end
C_BattleNet.GetFriendAccountInfo = function(i) return FRIENDS[i] end
C_BattleNet.SendWhisper = function(id, text) TestSent = { text, "BN", id } end
function BNGetNumFriends() return #FRIENDS end
SOUNDKIT.TELL_MESSAGE = 3081
function Object:GetUnboundedStringWidth() return #(self.text or "") * 6 end
function Object:Insert(text) self.text = (self.text or "") .. text end
function Object:SetFrameLevel(level) self.level = level end
-- A whisper event with its 13 arguments: text, sender, ..., Battle.net id.
function TestWhisper(event, text, name, bnID)
    TestFire(event, text, name, "", "", name, "", 0, 0, "", 0, 1, "", bnID)
end
