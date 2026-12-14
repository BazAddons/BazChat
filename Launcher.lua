-- SPDX-License-Identifier: GPL-2.0-or-later
---------------------------------------------------------------------------
-- BazChat: where its settings open from (BazLib's launcher): a minimap
-- button, the addon compartment menu, or off.
---------------------------------------------------------------------------
local _, private = ...
local host = BazChat
host.launcher = private.BazLauncher:Create({
    name = "BazChat", icon = "Interface\\Icons\\INV_Letter_15",
    version = function() return host.version end,
    store = function() return BazChatDB end,
    click = function(button)
        if button == "RightButton" then host.Copy:Open() else host:ShowOptions() end
    end,
    hints = { "Click for settings", "Right-click to copy chat" },
})
host.launcher:AddToSettings(host.settingsSpec)
host:OnInitialize(function() host.launcher:Initialize() end)
