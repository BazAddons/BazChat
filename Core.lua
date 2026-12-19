-- SPDX-License-Identifier: MIT
---------------------------------------------------------------------------
-- BazChat: host
--
-- BazChat shows chat in a window of its own. The game's chat windows keep
-- running out of sight, so every channel, whisper, link and other addon's
-- chat filter works as always: Capture.lua takes each message as the game
-- adds it, Format.lua dresses it (time, short channel name), History.lua
-- keeps it across reloads, and Window.lua draws it.
---------------------------------------------------------------------------
local _, private = ...
BazChat = private.BazHost:Create({
    title = "BazChat",
    db = "BazChatDB",
    -- /bchat is what earlier versions answered to; it still works.
    slash = { "/bazchat", "/bchat" },
    keep = { "position", "schema", "gameTimestamps", "whisperPositions", "tabOrder", "typed" },
    -- Version 007 started over: settings saved by an earlier version are
    -- in a shape this one doesn't use, so they're cleared once.
    migrate = function(db)
        if db.schema ~= 7 then
            -- Launcher choices are independent of the old settings schema.
            local mode, minimap, angle = db.launcherMode, db.minimap, db.minimapAngle
            wipe(db)
            db.launcherMode, db.minimap, db.minimapAngle = mode, minimap, angle
            db.schema = 7
        end
    end,
})
BazChat.BazSkin = private.BazSkin
BazChat.Settings = private.BazSettings
