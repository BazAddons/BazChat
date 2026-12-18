-- SPDX-License-Identifier: MIT
---------------------------------------------------------------------------
-- BazChat: every setting, in one spec
--
-- Each entry names its default here, beside the control that changes it.
-- The window's position is saved too, and kept by Reset all.
---------------------------------------------------------------------------
local host = BazChat

local Section, Add, Button = host:NewSettingsSpec()
local function Off() return not host:Get("enabled") end

Section("general", "General", 1)
Add("general", "enabled", "Use BazChat", "toggle", true, {
    desc = "Shows chat in BazChat's window instead of the game's. Switching it takes effect after a reload.",
})
Add("general", "look", "Look", "select", "game", { disabled = Off,
    values = { copper = "Copper border", game = "Game frame", minimal = "Minimal" },
    sorting = { "game", "copper", "minimal" },
    desc = "Game frame: the game's own window frame. Copper border: a slim copper edge and dark glass. Minimal: just the text, with the tabs and background showing while you point at chat." })
Add("general", "bgOpacity", "Background opacity", "slider", 0.75, { min = 0, max = 1, step = 0.05, format = "percent", live = true, disabled = Off,
    desc = "How see-through the window is behind the text." })
Add("general", "fade", "Fade when not in use", "toggle", false, { disabled = function() return Off() or host:Get("look") == "minimal" end,
    desc = "The frame, tabs and background fade away while you're not pointing at chat, and fade back in when you do. Typing doesn't bring them back. The messages stay. Minimal always works this way." })
Add("general", "locked", "Lock window", "toggle", false, { disabled = Off,
    desc = "Stops the window being moved or resized by accident." })

Section("size", "Size and text", 2)
Add("size", "lines", "Lines shown", "slider", 12, { min = 4, max = 40, step = 1, live = true, disabled = Off,
    desc = "How many lines of chat the window shows. Its height always fits a whole number of lines, so the top line is never cut in half. Dragging the corner snaps to whole lines too." })
Add("size", "width", "Width", "slider", 440, { min = 240, max = 1000, step = 10, live = true, disabled = Off })
Add("size", "fontFace", "Font", "select", "game", { disabled = Off,
    values = function() return host:FontChoices() end })
Add("size", "fontSize", "Text size", "slider", 13, { min = 9, max = 22, step = 1, live = true, disabled = Off })
Add("size", "lineSpacing", "Space between lines", "slider", 3, { min = 0, max = 12, step = 1, live = true, disabled = Off,
    desc = "Extra room under each line, in pixels. The window keeps the same number of lines and grows to fit." })

Section("messages", "Messages", 3)
Add("messages", "fadeMessages", "Fade old messages", "toggle", false, { disabled = Off,
    desc = "Each message fades away a while after it arrives. Point at chat, type, or scroll up to see them all again. Chat kept from before a reload starts faded." })
Add("messages", "fadeAfter", "Fade after", "slider", 60, { min = 10, max = 600, step = 10, disabled = function() return Off() or not host:Get("fadeMessages") end,
    desc = "How many seconds a message stays before it fades." })
Add("messages", "timestamps", "Timestamps", "select", "12h", { disabled = Off,
    values = { none = "None", ["12h"] = "7:58", ["12hs"] = "7:58:04", ["12hp"] = "7:58 PM", ["24h"] = "19:58", ["24hs"] = "19:58:04" },
    sorting = { "none", "12h", "12hs", "12hp", "24h", "24hs" },
    desc = "A time beside each message, in its own column so every message lines up. Click a time to copy that message." })
Add("messages", "shortChannels", "Short channel names", "toggle", true, { disabled = Off,
    desc = "[2. Trade - City] becomes [T], [Guild] becomes [G], [Party] becomes [P], and so on." })
Add("messages", "history", "Keep chat after a reload", "toggle", true, { disabled = Off,
    desc = "Chat is still there after a reload or logging back in, instead of starting empty. Kept for each character." })
Add("messages", "historyLines", "Messages kept per tab", "slider", 150, { min = 25, max = 500, step = 25, disabled = function() return Off() or not host:Get("history") end })

Section("whispers", "Whispers", 4)
local function NoWindows() return Off() or not host:Get("whisperWindows") end
Add("whispers", "whisperWindows", "Whisper windows", "toggle", false, { disabled = Off,
    desc = "Each whisper conversation gets a small window of its own, with the messages as bubbles: yours on the right, theirs on the left. Answer in the box at the bottom." })
Add("whispers", "whisperInChat", "Also show whispers in chat tabs", "toggle", false, { disabled = NoWindows,
    desc = "Whispers show in the chat tabs as well as in their windows." })
Add("whispers", "whisperPopup", "Open for new whispers", "toggle", true, { disabled = NoWindows,
    desc = "A new whisper opens its window. Off, it waits as a name above the chat window instead. In combat it always waits." })
Add("whispers", "whisperLines", "Messages kept per conversation", "slider", 100, { min = 25, max = 500, step = 25,
    disabled = function() return NoWindows() or not host:Get("history") end,
    desc = "Conversations are kept for each character while Keep chat after a reload is on." })
Button("whispers", "forgetWhispers", "Forget all conversations", function() host.Whispers:Forget() end, {
    disabled = NoWindows, confirm = true, confirmText = "Forget all whisper windows for this character, including messages, drafts and typed replies? General chat history is kept.",
})

Section("reset", "Start over", 90)
Button("reset", "resetAll", "Reset all BazChat settings", function() host:ResetSettings() end, {
    confirm = true, confirmText = "Reset every BazChat setting to its default? The window's position and your launcher choice are kept.",
})

host.defaults.fontFace = host.defaults.fontFace or "game"
