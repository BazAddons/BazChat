-- SPDX-License-Identifier: GPL-2.0-or-later
---------------------------------------------------------------------------
-- BazChat: settings pages
---------------------------------------------------------------------------
local host = BazChat

local INTRO = "Chat in a window of its own: times in a column, short channel names, copying, and chat that is still there after a reload. Right-click a tab for the game's own options for it: channels, text size, rename."

function host:RegisterBlizzardSettings()
    if self.settingsRegistered then return end
    self.settingsRegistered = true
    self:RegisterOptionsTable(self.name, { name = "BazChat", type = "group", args = {} })
    self:AddToSettings(self.name, "BazChat")

    local general = self.name .. "-General"
    self:RegisterOptionsTable(general, function()
        return self:BuildOptionsTableFromSpec(self.name, { name = "General", headers = true, intro = INTRO })
    end)
    self:AddToSettings(general, "General", self.name, 1)
end

function host:ShowOptions()
    self:OpenOptionsPanel(self.name)
end

host:OnInitialize(function() host:RegisterBlizzardSettings() end)

-- Keep an open settings page in step with changes made elsewhere.
host:OnSettingChanged(function()
    if host.RefreshVisibleOptions then host:RefreshVisibleOptions() end
end)
