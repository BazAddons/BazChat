-- SPDX-License-Identifier: MIT
---------------------------------------------------------------------------
-- BazChat: taking messages from the game's chat windows
--
-- The game's chat windows keep doing their job (joining channels,
-- applying chat filters, formatting each message), only out of sight.
-- Each message they add is handed to BazChat's window, which shows the
-- game's chat windows as its tabs.
--
-- Stepping aside means: the windows, their tabs and the chat buttons are
-- made invisible and stop taking the mouse, and each window's input box
-- moves into BazChat's window, where it works as it always has. Nothing
-- is destroyed, so switching BazChat off and reloading brings everything
-- back. The game's own timestamps are switched off while BazChat shows
-- its own, and put back when it's switched off.
---------------------------------------------------------------------------
local host = BazChat
local Capture = {}
host.Capture = Capture

local hooked, stepped = {}, {}
local onMessage

-- The chat windows the game has, built-in and temporary (whispers).
function Capture.Frames()
    local list = {}
    for _, name in ipairs(CHAT_FRAMES or {}) do
        local frame = _G[name]
        if frame then list[#list + 1] = frame end
    end
    return list
end

-- The tabs to show, in the game's order: windows that are shown or
-- docked. Each is { id, name, frame }.
function Capture.Tabs()
    local tabs = {}
    for _, frame in ipairs(Capture.Frames()) do
        local id = frame:GetID()
        local info = (FCF_GetChatWindowInfo or GetChatWindowInfo)
        local name, _, _, _, _, _, shown, _, docked = info(id)
        if (shown or docked or frame.isTemporary) and name and name ~= "" then
            tabs[#tabs + 1] = { id = id, name = name, frame = frame, order = docked or (100 + id) }
        end
    end
    table.sort(tabs, function(a, b) return a.order < b.order end)
    return tabs
end

local function Hook(frame)
    if hooked[frame] then return end
    hooked[frame] = true
    hooksecurefunc(frame, "AddMessage", function(self, text, r, g, b)
        if onMessage then onMessage(self:GetID(), text, r, g, b) end
    end)
end

-- Out of sight, and kept there: the game fades its chat in and out by
-- setting alpha, so each fade is answered by setting it back to 0.
local function Vanish(region)
    if not region or stepped[region] then return end
    stepped[region] = true
    region:SetAlpha(0)
    if region.EnableMouse then region:EnableMouse(false) end
    if region.EnableMouseWheel then region:EnableMouseWheel(false) end
    hooksecurefunc(region, "SetAlpha", function(self, alpha)
        if alpha ~= 0 and stepped[self] then self:SetAlpha(0) end
    end)
end

-- The tab bar's scroll frame takes the mouse on its own, so it's named
-- here as well as the tab bar: invisible, it would still catch clicks and
-- the mouse wheel over BazChat's tabs.
local BUTTONS = { "GeneralDockManager", "GeneralDockManagerScrollFrame", "GeneralDockManagerScrollFrameChild",
    "GeneralDockManagerOverflowButton", "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton",
    "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton", "TextToSpeechButton", "ChatAlertFrame" }

local function StepAside(frame, window)
    Hook(frame)
    Vanish(frame)
    Vanish(_G[frame:GetName() .. "Tab"])
    local box = frame.editBox
    if box and box:GetParent() ~= window then
        box:SetParent(window)
        host.Window:PlaceInput(box)
        box:HookScript("OnShow", function(self) host.Window:PlaceInput(self) end)
    end
    if box then host.Window.Remember(box, host.Window.Typed()) end
end

-- Starts taking messages; handler(tabID, text, r, g, b).
function Capture.Start(window, handler)
    onMessage = handler
    for _, frame in ipairs(Capture.Frames()) do StepAside(frame, window) end
    for _, name in ipairs(BUTTONS) do
        if _G[name] and name ~= "ChatAlertFrame" then Vanish(_G[name]) end
    end
    -- Whisper windows open as they're needed.
    if FCF_OpenTemporaryWindow then
        hooksecurefunc("FCF_OpenTemporaryWindow", function()
            for _, frame in ipairs(Capture.Frames()) do StepAside(frame, window) end
            host.Window:RefreshTabs()
        end)
    end
    -- A new window (the + tab, or the game's own menu) steps aside like
    -- the rest and becomes a tab, starting empty and shown.
    if FCF_OpenNewWindow then
        hooksecurefunc("FCF_OpenNewWindow", function()
            for _, frame in ipairs(Capture.Frames()) do StepAside(frame, window) end
            host.Window:RefreshTabs()
        end)
        -- The id it used is in its result, which a hook doesn't see, so
        -- the + tab asks for the window through Capture.NewWindow instead.
    end
    -- Renamed or closed from the game's tab menu.
    for _, name in ipairs({ "FCF_SetWindowName", "FCF_Close" }) do
        if _G[name] then hooksecurefunc(name, function() host.Window:QueueTabs() end) end
    end
    -- The game's timestamps would sit beside BazChat's own.
    if C_CVar and C_CVar.GetCVar then
        local current = C_CVar.GetCVar("showTimestamps")
        if current and current ~= "none" then
            host:Set("gameTimestamps", current)
            C_CVar.SetCVar("showTimestamps", "none")
        end
    end
end

-- The + tab: the game asks for the new window's name, then opens it.
-- Afterwards the newest window (the one not there before) is shown.
function Capture.NewWindow()
    local before = {}
    for _, tab in ipairs(Capture.Tabs()) do before[tab.id] = true end
    -- Forgotten after a minute, so a cancelled name box can't later claim
    -- a whisper window.
    before.until_ = GetTime() + 60
    Capture.waitingFor = before
    if FCF_NewChatWindow then FCF_NewChatWindow() end
end

-- Switched off: the game's timestamps go back the way they were.
function Capture.RestoreTimestamps()
    local saved = host:Get("gameTimestamps")
    if saved and C_CVar and C_CVar.SetCVar then
        C_CVar.SetCVar("showTimestamps", saved)
        host:Set("gameTimestamps", nil)
    end
end

-- The game's own menu for a tab: channels, text size, rename, close.
function Capture.OpenTabMenu(id)
    local tab = _G["ChatFrame" .. id .. "Tab"]
    if tab and FCF_Tab_OnClick then FCF_Tab_OnClick(tab, "RightButton") end
end
