-- SPDX-License-Identifier: GPL-2.0-or-later
---------------------------------------------------------------------------
-- BazChat: copying chat
--
-- The game won't let you select chat text. BazChat opens it in a box you
-- can select from: a whole tab (the copy button, or /bazchat copy), or
-- one message (click its time), already selected, ready for Ctrl+C.
---------------------------------------------------------------------------
local host = BazChat
local Format, Skin = host.Format, host.BazSkin
local Copy = {}
host.Copy = Copy

local box, scroll, panel

local function Build()
    panel = CreateFrame("Frame", "BazChatCopyFrame", UIParent)
    panel:SetSize(560, 340)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    Skin.CreateBorder(panel, { fillAlpha = 0.95 })
    table.insert(UISpecialFrames, "BazChatCopyFrame")

    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.title:SetPoint("TOPLEFT", 14, -12)
    panel.hint = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.hint:SetPoint("TOPRIGHT", -36, -14)
    panel.hint:SetText("Ctrl+C to copy, Escape to close")

    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButtonNoScripts")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() panel:Hide() end)

    scroll = CreateFrame("ScrollFrame", nil, panel, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -36)
    scroll:SetPoint("BOTTOMRIGHT", -30, 14)
    box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(ChatFontNormal)
    box:SetWidth(500)
    box:SetScript("OnEscapePressed", function() panel:Hide() end)
    scroll:SetScrollChild(box)
    panel:Hide()
end

-- The text for one message, or for every message in the tab.
function Copy.Text(entry)
    local function Line(e)
        local plain = Format.Plain(e.text)
        if not plain then return nil end
        local stamp = Format.Time(e.t)
        return stamp ~= "" and (stamp .. "  " .. plain) or plain
    end
    if entry then return Line(entry) or "" end
    local out = {}
    for _, e in ipairs(host.Window:Entries()) do
        local line = Line(e)
        if line then out[#out + 1] = line end
    end
    return table.concat(out, "\n")
end

-- entry: one message; nil for the whole tab shown.
function Copy:Open(entry)
    if not panel then Build() end
    local text = Copy.Text(entry)
    panel.title:SetText(entry and "Copy message" or "Copy chat")
    box:SetText(text)
    panel:Show()
    box:SetFocus()
    box:HighlightText()
    if not entry then C_Timer.After(0, function() scroll:SetVerticalScroll(scroll:GetVerticalScrollRange()) end) end
    self.text = text
end

function Copy:IsShown() return panel and panel:IsShown() or false end

host:AddCommand("copy", "copy the chat in the tab you're looking at", function() Copy:Open() end)
