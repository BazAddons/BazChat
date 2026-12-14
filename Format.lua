-- SPDX-License-Identifier: GPL-2.0-or-later
---------------------------------------------------------------------------
-- BazChat: dressing a message
--
-- Time: the time beside a message, in the style you picked.
-- Shorten: channel names cut down to a letter or two. The name stays a
-- link, so clicking it still starts a reply in that channel.
-- Plain: a message as plain text, for copying.
--
-- Some messages reach addons as secret values (in combat, in some
-- instances). Those can be shown but not read, so they pass through
-- untouched: no short names, no copying, not kept across a reload.
---------------------------------------------------------------------------
local host = BazChat
local Format = {}
host.Format = Format

local function IsSecret(value) return issecretvalue and issecretvalue(value) end
Format.IsSecret = IsSecret

local STYLES = {
    ["12h"] = "%I:%M", ["12hs"] = "%I:%M:%S", ["12hp"] = "%I:%M %p",
    ["24h"] = "%H:%M", ["24hs"] = "%H:%M:%S",
}

-- The time for a message, or "" with timestamps off. 12-hour times drop
-- the leading zero: 7:58, not 07:58.
function Format.Time(when, style)
    local pattern = STYLES[style or host:Get("timestamps")]
    if not pattern or not when then return "" end
    local text = date(pattern, when)
    if pattern:sub(1, 2) == "%I" then text = text:gsub("^0", "") end
    return text
end

-- The widest a time can be in a style, for sizing the time column.
function Format.WidestTime(style)
    local pattern = STYLES[style or host:Get("timestamps")]
    if not pattern then return "" end
    return (pattern:gsub("%%I", "88"):gsub("%%H", "88"):gsub("%%M", "88"):gsub("%%S", "88"):gsub("%%p", "PM"))
end

-- Short names, by the channel's own name (numbers and zones dropped).
local SHORT = {
    guild = "G", officer = "O", party = "P", ["party leader"] = "PL", raid = "R", ["raid leader"] = "RL",
    ["raid warning"] = "RW", instance = "I", ["instance leader"] = "IL",
    general = "Gen", trade = "T", localdefense = "LD", ["local defense"] = "LD",
    lookingforgroup = "LFG", ["looking for group"] = "LFG", worlddefense = "WD", ["world defense"] = "WD",
    guildrecruitment = "GR", ["guild recruitment"] = "GR", services = "S", newcomerchat = "N",
}

-- "2. Trade - City" -> "T"; "Guild" -> "G"; a channel of your own keeps
-- its name, without its number.
function Format.ShortName(name)
    local bare = name:gsub("^%d+%.%s*", ""):gsub("%s+%-%s+.*$", "")
    return SHORT[bare:lower()] or bare
end

function Format.Shorten(text)
    if IsSecret(text) or type(text) ~= "string" then return text end
    return (text:gsub("(|Hchannel:[^|]*|h)%[([^%]]*)%](|h)", function(open, name, close)
        return open .. "[" .. Format.ShortName(name) .. "]" .. close
    end))
end

-- A message as plain text: colors, textures and link codes taken out,
-- the words of a link kept.
function Format.Plain(text)
    if IsSecret(text) or type(text) ~= "string" then return nil end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    text = text:gsub("|H.-|h(.-)|h", "%1")
    text = text:gsub("|T.-|t", ""):gsub("|A.-|a", "")
    return text
end
