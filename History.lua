-- SPDX-License-Identifier: GPL-2.0-or-later
---------------------------------------------------------------------------
-- BazChat: chat kept across reloads
--
-- Each tab's recent messages are saved for the character (BazChatHistory,
-- per character), up to "Messages kept per tab". Secret messages are never
-- saved: they can't be read.
---------------------------------------------------------------------------
local host = BazChat
local Format = host.Format
local History = {}
host.History = History

local function Store()
    BazChatHistory = type(BazChatHistory) == "table" and BazChatHistory or {}
    return BazChatHistory
end

function History.Add(tab, entry)
    if not host:Get("history") or entry.secret then return end
    local store = Store()
    local list = store[tab] or {}
    store[tab] = list
    list[#list + 1] = { t = entry.t, text = entry.text, r = entry.r, g = entry.g, b = entry.b }
    local keep = tonumber(host:Get("historyLines")) or 150
    while #list > keep do table.remove(list, 1) end
end

-- What was kept for a tab, oldest first.
function History.Get(tab)
    if not host:Get("history") then return {} end
    local list = Store()[tab]
    return type(list) == "table" and list or {}
end

function History.Clear() BazChatHistory = {} end

-- A tab's kept chat, dropped when a new window takes its place.
function History.Forget(tab) Store()[tab] = nil end

host:OnSettingChanged(function(key)
    if key == "history" and not host:Get("history") then History.Clear() end
end)
