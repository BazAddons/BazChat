-- Loads BazChat the way the client would and drives it through its paths.
-- Run with: python tests/run.py
local function check(cond, message) if not cond then error(message, 2) end end

BazChat.AddToSettings = function() end
-- Settings saved by an earlier version are cleared once; kept chat stays.
BazChatDB = { profiles = { Default = {} }, someOldSetting = true }
BazChatHistory = { [1] = { { t = 1000, text = "From last time", r = 1, g = 1, b = 0 } } }
TestFire("ADDON_LOADED", "BazChat")
TestFire("PLAYER_LOGIN")
local host = BazChat
local Window, Format, Copy, History = host.Window, host.Format, host.Copy, host.History
check(host:IsReady(), "initialized")
check(BazChatDB.profiles == nil and BazChatDB.someOldSetting == nil and BazChatDB.schema == 7, "old settings cleared")
check(SlashCmdList.BAZCHAT and SLASH_BAZCHAT2 == "/bchat", "/bchat still works")
check(host._optionsTables["BazChat-General"].func().args.lines, "settings page")
check(host._userGuides and host._userGuides.BazChat and #host._userGuides.BazChat.pages >= 5, "user manual written")
-- Manual markup: every {setting:...} names a real setting, and the names
-- and **highlights** come out in gold.
check(#host:UserGuideProblems("BazChat") == 0, "every setting the manual names exists")
host:RegisterUserGuide("MarkupTest", { pages = { { title = "T", blocks = {
    { type = "paragraph", text = "{setting:noSuchThing|Pets} and {setting:noSuchThing} and **keys**" },
    { type = "paragraph", text = "{default:fade} {default:look} {default:bgOpacity} {default:lines}" } } } } })
check(host._optionsTables["UserGuide_MarkupTest"].func().args.block3.text == "Off Game frame 75% 12", "starting values read from the settings")
local markupText = host._optionsTables["UserGuide_MarkupTest"].func().args.block2.text
check(markupText:find("|cffffd700Pets|r", 1, true) and markupText:find("noSuchThing?", 1, true) and markupText:find("|cffffd700keys|r", 1, true), "fallback name, unknown flagged, highlight")
check(#host:UserGuideProblems("MarkupTest") == 1, "only the one without a fallback is a problem")
local guideText = {}
for _, block in pairs(host._optionsTables["UserGuide_BazChat"].func().args) do
    if type(block.text) == "string" then guideText[#guideText + 1] = block.text end
end
guideText = table.concat(guideText, "\n")
check(guideText:find("|cffffd700Lock window|r", 1, true) and not guideText:find("{setting:", 1, true) and not guideText:find("**", 1, true), "markup becomes gold text")

-- The game's chat steps aside, and its input box moves into BazChat.
local frame = Window:Frame()
check(frame and frame:IsShown() ~= false, "window built")
check(GeneralDockManagerScrollFrame.mouse == false and GeneralDockManagerScrollFrame.wheel == false, "game's tab bar doesn't catch the mouse")
check(ChatFrame1:GetAlpha() == 0 and ChatFrame1Tab:GetAlpha() == 0 and GeneralDockManager:GetAlpha() == 0, "game's chat out of sight")
ChatFrame1:SetAlpha(1)
check(ChatFrame1:GetAlpha() == 0, "and kept out of sight when the game fades it in")
check(ChatFrame1EditBox:GetParent() == frame, "input box moved into BazChat")
check(TestCVars.showTimestamps == "none" and host:Get("gameTimestamps") == "%H:%M ", "game's timestamps off, remembered")

-- Tabs from the game's chat windows.
local tabs = Window.TabList()
check(#tabs == 2 and tabs[1].name == "General" and tabs[2].name == "Combat Log", "tabs from the game's windows")
check(Window.Active() == 1, "General selected")

-- Messages the game adds show in BazChat, newest at the bottom.
local list = Window:Entries(1)
check(list[1].text == "From last time", "kept chat comes first")
ChatFrame1:AddMessage("|Hchannel:channel:2|h[2. Trade - City]|h [Rhea]: Selling Arcanite, 20g", 1, 0.75, 0.75)
ChatFrame1:AddMessage("Baz has come online.", 1, 1, 0)
TestAdvance(0.1)
check(#Window:Entries(1) == 3, "messages captured")
check(Window.shownRows == 3, "all three drawn")

-- Short channel names, still a link.
check(Format.ShortName("2. Trade - City") == "T" and Format.ShortName("Guild") == "G" and Format.ShortName("Party Leader") == "PL", "short names")
check(Format.ShortName("5. MyChannel") == "MyChannel", "own channel keeps its name")
check(Format.Shorten("|Hchannel:channel:2|h[2. Trade - City]|h hi") == "|Hchannel:channel:2|h[T]|h hi", "shortened, still a link")
check(Format.Shorten("|Hchannel:GUILD|h[Guild]|h [Baz]: hi"):find("|h%[G%]|h"), "guild shortened")

-- Timestamps.
local t = time({ year = 2026, month = 12, day = 13, hour = 19, min = 58, sec = 4 })
check(Format.Time(t, "12h") == "7:58" and Format.Time(t, "24h") == "19:58" and Format.Time(t, "12hs") == "7:58:04", "time styles")
check(Format.Time(t, "12hp") == "7:58 PM" and Format.Time(t, "none") == "", "PM and none")

-- Height in whole lines: the message area is lines x line height.
local lineH = Window.LineHeight()
host:Set("lines", 10)
check(frame:GetHeight() == Window.HeightFor(10), "window fits 10 lines")
check(Window.LinesFor(Window.HeightFor(10) + lineH * 0.4) == 10, "a drag just past a line snaps back")
check(Window.LinesFor(Window.HeightFor(10) + lineH * 0.6) == 11, "a drag most of a line on snaps forward")

-- A long message wraps onto whole extra lines, and a full window stops at
-- its top line.
host:Set("lines", 4)
host:Set("width", 240)
for i = 1, 3 do ChatFrame1:AddMessage(string.rep("long message ", 6) .. i) end
TestAdvance(0.1)
check(Window.shownRows <= 4, "never more lines than the window holds")

-- A long message wraps onto more lines instead of being cut off, even
-- in a row that last held a one-line message.
host:Set("lines", 12)
host:Set("lineSpacing", 3)
check(Window.LineHeight() == 17, "a line is the text plus the gap")
ChatFrame1:AddMessage("short")
TestAdvance(0.1)
ChatFrame1:AddMessage(string.rep("wrap me please ", 8))
TestAdvance(0.1)
local newest = Window:Rows()[1].text
check(newest.h == 2 * Window.LineHeight(), "long message gets both its lines (" .. tostring(newest.h) .. ")")

-- Scrolling up and back.
Window:Scroll(2)
check(Window.Offset() == 2, "scrolled up two messages")
ChatFrame1:AddMessage("while away 1")
ChatFrame1:AddMessage("while away 2")
TestAdvance(0.1)
check(Window.Missed() == 2, "counts messages that came in while scrolled up")
Window:ScrollToNewest()
check(Window.Offset() == 0 and Window.Missed() == 0, "back to newest")

-- Unread tabs, switching tabs, and the game's menu on right-click.
ChatFrame2:AddMessage("You hit a Kobold for 12.")
check(#Window:Entries(2) == 1, "combat log captured on its own tab")
Window:Select(2)
check(Window.Active() == 2, "switched to Combat Log")
Capture = host.Capture
host.Capture.OpenTabMenu(1)
check(TestTabMenu and TestTabMenu.tab == ChatFrame1Tab and TestTabMenu.button == "RightButton", "right-click opens the game's tab menu")
Window:Select(1)

-- New tabs: + asks the game for a named window, which becomes a tab,
-- shown and empty; renaming and closing from the game's menu follow.
check(Window.plus and Window.plus:IsShown() ~= false, "a + after the tabs")
BazChatHistory[3] = { { t = 1, text = "left over", r = 1, g = 1, b = 1 } }
TestNewName = nil
Window.plus.scripts.OnClick(Window.plus)
check(#Window.TabList() == 2, "cancelled: no new tab")
TestNewName = "Trade"
Window.plus.scripts.OnClick(Window.plus)
local tabs3 = Window.TabList()
check(#tabs3 == 3 and tabs3[3].name == "Trade" and Window.Active() == 3, "new tab shown")
check(#Window:Entries(3) == 0 and BazChatHistory[3] == nil, "and starts empty")
check(ChatFrame3:GetAlpha() == 0 and ChatFrame3Tab:GetAlpha() == 0 and ChatFrame3EditBox:GetParent() == frame, "its game window steps aside too")
ChatFrame3:AddMessage("WTS Arcanite")
check(Window:Entries(3)[1].text == "WTS Arcanite", "and its messages arrive")
FCF_SetWindowName(ChatFrame3, "Market")
TestAdvance(0.1)
check(Window.TabList()[3].name == "Market", "renamed")
FCF_Close(ChatFrame3)
TestAdvance(0.1)
check(#Window.TabList() == 2 and Window.Active() == 1, "closed, back to the first tab")
TestNewName = nil

-- Links work, and every message sits on a line boundary.
local area = Window:Lines()
check(area.hyperlinks and area.clips, "links on, top edge clips")
area.scripts.OnHyperlinkClick(area, "item:123", "[Sword]", "LeftButton")
check(TestItemRef == "item:123", "clicking a link does what the game's chat does")
for i = 1, Window.shownRows do
    local y = Window:Rows()[i].text.points[1][5]
    check(y % Window.LineHeight() == 0, "message " .. i .. " starts on a line boundary")
end

-- Copy: plain text, colors and link codes taken out.
check(Format.Plain("|cffff0000Red|r |Hitem:123|h[Sword]|h|T123:0|t") == "Red [Sword]", "plain text")
local one = { t = t, text = "|Hplayer:Rhea|h[Rhea]|h: hi", r = 1, g = 1, b = 1 }
host:Set("timestamps", "24h")
check(Copy.Text(one) == "19:58  [Rhea]: hi", "one message copied with its time")
Copy:Open(one)
check(BazChatCopyFrame.NineSlice.layout == "ButtonFrameTemplateNoPortrait" and not BazChatCopyFrame.bazBorder,
    "copy uses the standard options frame")
check(BazChatCopyFrame.TitleText:GetText() == "Copy message" and BazChatCopyFrame.bazClose:IsShown(), "single message title and X")
check(Copy:IsShown() and Copy.text == "19:58  [Rhea]: hi", "copy box opens with it")
Copy:Open()
check(BazChatCopyFrame.TitleText:GetText() == "Copy chat", "same standard frame for the whole tab")
check(Copy.text:find("Baz has come online.", 1, true), "whole tab copied")

-- History: kept per tab, trimmed, secrets never kept.
check(#BazChatHistory[1] >= 3, "chat kept for next time")
host:Set("historyLines", 25)
for i = 1, 40 do ChatFrame1:AddMessage("spam " .. i) end
check(#BazChatHistory[1] == 25, "trimmed to the limit")
issecretvalue = function(v) return v == "SECRET" end
local before = #BazChatHistory[1]
ChatFrame1:AddMessage("SECRET")
check(Window:Entries(1)[#Window:Entries(1)].secret, "secret message shown")
check(#BazChatHistory[1] == before and BazChatHistory[1][before].text ~= "SECRET", "secret message not kept")
TestAdvance(0.1)
issecretvalue = function() return false end
host:Set("history", false)
check(next(BazChatHistory) == nil, "turning history off clears it")

-- Looks.
host:Set("look", "game")
check(frame.game and frame.bazGame == frame.game and frame.game.layout == "ButtonFrameTemplateNoPortrait" and frame.game:IsShown(), "game frame look")
check(ChatFrame1EditBox.points[1][5] == 2, "game frame: input text centered in its dark space")
check(frame:GetHeight() == Window.HeightFor(tonumber(host:Get("lines"))) and Window.LinesFor(frame:GetHeight()) == tonumber(host:Get("lines")),
    "game frame: room above the divider, still whole lines")
host:Set("timestamps", "none")
local firstRow = Window:Rows()[1]
check(area.points[1][4] == 14 and firstRow.text.points[1][4] == 0 and not firstRow.time:IsShown(),
    "game frame, no times: messages start at the inset")
host:Set("timestamps", "24h")
local column = firstRow.text.points[1][4]
check(area.points[1][4] == 14 and area.points[2][4] == -8, "game frame: inset the time column and keep the right edge")
check(firstRow.time:IsShown() and firstRow.time.points[1][4] == -column and column - firstRow.time:GetWidth() == 8,
    "time and wrapped message keep their shared alignment and gap")
local cut = frame.game.divider.coords
check(frame.game.divider.atlas == "_UI-Frame-Metal-EdgeTop" and math.abs(cut[3] - 71 / 190) < 0.001 and math.abs(cut[4] - 87 / 190) < 0.001,
    "game frame: the bar under the title, cut from the frame's own gold art")
host:Set("look", "minimal")
TestMouseOver = false
Window:UpdateFade()
check(frame.minimalBg:IsShown() and frame.minimalBg:GetAlpha() == 0, "minimal: no background at rest")
TestMouseOver = true
Window:UpdateFade()
check(frame.minimalBg:GetAlpha() > 0, "minimal: background while pointing at chat")
-- The input box: the game's art in the game frame look, our own otherwise.
local style = Window.Styled(ChatFrame1EditBox)
check(style and ChatFrame1EditBoxLeft:GetAlpha() == 0 and not style.strip:IsShown(), "minimal: no box art at rest")
ChatFrame1EditBox.focus = true
ChatFrame1EditBox.scripts.OnEditFocusGained(ChatFrame1EditBox)
check(style.strip:IsShown(), "minimal: a strip while typing")
ChatFrame1EditBox.focus = nil
ChatFrame1EditBox.scripts.OnEditFocusLost(ChatFrame1EditBox)
host:Set("look", "game")
check(ChatFrame1EditBoxLeft:GetAlpha() == 0 and not style.line:IsShown() and not style.strip:IsShown(), "game frame: no box art")
host:Set("look", "copper")
check(ChatFrame1EditBoxFocusMid:GetAlpha() == 0 and style.line:IsShown(), "copper: copper line, game art gone")
check(frame.copper and frame.copper:IsShown() ~= false and not (frame.game and frame.game:IsShown()), "copper look")

-- Fade when not in use: the frame fades out after a moment away and back
-- in on hover; the messages never fade.
host:Set("fade", true)
TestMouseOver = false
Window:UpdateFade(0.5)
check(Window.FadeLevel() == 1, "waits a moment before fading")
for _ = 1, 20 do Window:UpdateFade(0.1) end
check(Window.FadeLevel() == 0 and frame.copper:GetAlpha() == 0 and frame.copyButton:GetParent():GetAlpha() == 0, "frame and tabs faded out")
check(Window:Lines():GetAlpha() ~= 0, "messages stay")
ChatFrame1EditBox.focus = true
for _ = 1, 5 do Window:UpdateFade(0.1) end
check(Window.FadeLevel() == 0, "pressing Enter to type doesn't bring it back")
ChatFrame1EditBox.focus = nil
TestMouseOver = true
Window:UpdateFade(0.05)
check(Window.FadeLevel() > 0 and Window.FadeLevel() < 1, "fades in on hover")
Window:UpdateFade(0.2)
check(Window.FadeLevel() == 1, "and quickly")
TestMouseOver = false
host:Set("fade", false)
for _ = 1, 30 do Window:UpdateFade(0.1) end
check(Window.FadeLevel() == 1, "off: never fades")

-- Fade old messages: each fades on its own timer; pointing at chat shows
-- them all; kept chat starts faded.
host:Set("fadeMessages", true)
host:Set("fadeAfter", 10)
TestMouseOver = false
ChatFrame1:AddMessage("older")
TestAdvance(6)
ChatFrame1:AddMessage("newer")
TestAdvance(5)
local older, newer
for _, e in ipairs(Window:Entries(1)) do if e.text == "older" then older = e elseif e.text == "newer" then newer = e end end
check(Window.MessageAlpha(older) < 1 and Window.MessageAlpha(newer) == 1, "older message fading, newer one not yet")
TestAdvance(3)
check(Window.MessageAlpha(older) == 0, "older message gone")
check(Window.MessageAlpha({ t = 1 }) == 0, "kept chat starts faded")
TestMouseOver = true
Window:FadeMessages(0.05)
check(Window.MessageAlpha(older) > 0 and Window.MessageAlpha(older) < 1, "pointing at chat fades them in")
Window:FadeMessages(0.2)
check(Window.MessageAlpha(older) == 1, "all the way")
TestMouseOver = false
Window:FadeMessages(0.5)
check(Window.MessageAlpha(older) == 1, "waits a moment, like the frame")
Window:FadeMessages(0.4)
Window:FadeMessages(0.2)
check(Window.MessageAlpha(older) > 0 and Window.MessageAlpha(older) < 1, "and fades them out again")
Window:FadeMessages(1)
check(Window.MessageAlpha(older) == 0, "all the way")
Window:Scroll(1)
Window:FadeMessages(1)
check(Window.MessageAlpha(older) == 1, "scrolling up shows them all")
Window:ScrollToNewest()
Window:FadeMessages()
host:Set("fadeMessages", false)
check(Window.MessageAlpha(older) == 1, "off: never fade")

-- Error reports, shared by every Baz addon: caught once, counted on
-- repeats, merged from each addon's saved copy without counting twice,
-- old reports taken over, shown in a window, cleared.
local Errors = BazLibShared.Errors
check(host.commands.errors, "an errors command")
Errors:Clear()
geterrorhandler()("Interface/AddOns/BazGPS/CompassQuests.lua:35: boom")
geterrorhandler()("Interface/AddOns/BazGPS/CompassQuests.lua:35: boom")
local list = Errors:List()
check(#list == 1 and list[1].count == 2 and list[1].source == "BazGPS", "caught once, counted twice, blamed on the right addon")
Errors:OnEvent("ADDON_ACTION_BLOCKED", "BazGPS", "Button:SetPropagateMouseClicks()")
check(#list == 2 and list[2].kind == "Blocked action" and list[2].message:find("BazGPS -> Button:SetPropagateMouseClicks", 1, true), "blocked actions caught")
-- Another addon's saved copy holds the same two reports, plus one more:
-- the same ones aren't counted twice, the new one joins.
local other = { errors = {}, dropped = 0 }
for _, e in ipairs(list) do
    local copy = {}
    for k, v in pairs(e) do copy[k] = v end
    other.errors[#other.errors + 1] = copy
end
local extra = {}
for k, v in pairs(list[1]) do extra[k] = v end
extra.uid, extra.message, extra.last = "older:1", "something else", "2026-12-01 10:00:00"
other.errors[#other.errors + 1] = extra
BazErrorsDB = other
Errors:OnEvent("ADDON_LOADED", "BazChat")
check(#Errors:List() == 3 and BazErrorsDB ~= other, "merged: one new report, none counted twice; the one list handed back")
check(Errors:List()[1].message == "something else", "oldest first")
for _, e in ipairs(Errors:List()) do
    if e.message:find("boom") then check(e.count == 2, "repeat count kept, not doubled") end
end
-- Reports saved the old way (no ids) are taken over once.
Errors:Register("OldAddon", { legacy = "OldAddonDevDB" })
OldAddonDevDB = { errors = { { message = "from before", stack = "x", version = "1", kind = "Lua error", source = "OldAddon",
    client = "1", build = "1", interface = "1", locale = "enUS", first = "2026-11-01 09:00:00", last = "2026-11-01 09:00:00", count = 3 } }, dropped = 0 }
Errors:OnEvent("ADDON_LOADED", "OldAddon")
check(OldAddonDevDB == nil and Errors:List()[1].message == "from before" and Errors:List()[1].count == 3, "old reports taken over")
-- The window and the commands.
host:Command("errors")
check(BazErrorsFrame and BazErrorsFrame.bazClose and BazErrorsFrame.reportText:find("Baz error report", 1, true), "report window opens")
host:Command("errors all")
check(BazErrorsFrame.reportText:find("------------------------------", 1, true), "all reports at once")
host:Command("errors clear")
check(#Errors:List() == 0, "cleared")

-- Switching off asks for a reload and puts the game's timestamps back.
-- Tabs drag left and right: the dragged one follows the mouse along the
-- bar only, the others slide aside, and the order is kept.
local tabList = Window.TabList()
check(#tabList >= 2, "two tabs to drag")
local firstID, secondID = tabList[1].id, tabList[2].id
local buttons = Window.TabButtons()
local dragged = buttons[1]
host:Set("locked", true)
TestShift = true
dragged.scripts.OnDragStart(dragged)
check(frame.moving and not Window.Dragging(), "Shift-drag moves locked chat without reordering")
TestShift = false
dragged.scripts.OnDragStop(dragged)
check(not frame.moving and host:Get("locked"), "Chat stays locked after moving")
host:Set("locked", false)
TestCursorX, TestCursorY = dragged.x + 5, 300
dragged.scripts.OnDragStart(dragged)
-- Moved a little at a time, as a hand does; the dragged tab keeps its
-- name and the order changes once, not back and forth.
local name = dragged.label:GetText()
local flips, last = 0, Window.TabList()[1].id
for step = 1, 60 do
    TestCursorX = dragged.x + 5 + step * 4
    TestCursorY = 300 + step * 7
    TestAdvance(1 / 60)
    check(dragged.id == firstID and dragged.label:GetText() == name, "the dragged tab keeps its name")
    if Window.TabList()[1].id ~= last then flips = flips + 1; last = Window.TabList()[1].id end
end
check(flips == 1, "the order changed once, no jitter")
TestCursorX, TestCursorY = 600, 900
TestAdvance(0.5)
check(Window.TabList()[1].id == secondID and Window.TabList()[2].id == firstID, "dragged past its neighbor")
check(select(5, dragged:GetPoint(1)) == 0, "only left and right, never up or down")
check(buttons[2].x > 0 and math.abs(buttons[1].x - buttons[2].x) > 1, "the neighbor slid over")
dragged.scripts.OnDragStop(dragged)
TestAdvance(1)
local order = host:Get("tabOrder")
check(order[1] == secondID and order[2] == firstID, "new order kept")
for _, b in ipairs(buttons) do
    if b:IsShown() then check(b.x == b.targetX, "every tab settled in its place") end
end
Window:RefreshTabs()
check(Window.TabList()[1].id == secondID, "and used when the tabs are read again")
host:Set("tabOrder", nil)
Window:RefreshTabs()

-- Whisper windows: off at first, whispers stay in the chat tabs.
local Whispers = host.Whispers
TestWhisper("CHAT_MSG_WHISPER", "hello?", "Thrall-Camelot")
check(Whispers:Window("p:thrall-camelot") == nil, "off: no window")
check(not TestFilters.CHAT_MSG_WHISPER(nil, "CHAT_MSG_WHISPER", "hello?", "Thrall-Camelot"), "off: chat tabs keep whispers")

host:Set("whisperWindows", true)
host:Set("history", true)
local sounds = TestSoundsPlayed or 0
TestWhisper("CHAT_MSG_WHISPER", "hey, are you around for the dungeon later tonight? we need a healer", "Thrall-Camelot")
local thrall = Whispers:Window("p:thrall-camelot")
check(thrall.NineSlice and thrall.TitleText and thrall.bazClose, "whispers use the standard BazLib window")
thrall.bazClose.scripts.OnClick(thrall.bazClose)
check(not thrall:IsShown() and #Whispers.Docked() == 0, "BazLib close dismisses without docking")
Whispers:Open("p:thrall-camelot")
check(thrall and thrall:IsShown() and thrall.TitleText:GetText() == "Thrall", "a new whisper opens its window")
check(thrall.bubbles[1]:IsShown() and thrall.bubbles[1]:GetPoint(1) == "BOTTOMLEFT", "theirs on the left")
check(TestFilters.CHAT_MSG_WHISPER(nil, "CHAT_MSG_WHISPER", "x", "Thrall-Camelot") == true, "left out of the chat tabs")
check(TestSoundsPlayed == sounds + 1 and TestLastTell[1] == "Thrall-Camelot", "whisper sound and reply target, as the game does")
host:Set("whisperInChat", true)
check(TestFilters.CHAT_MSG_WHISPER(nil, "CHAT_MSG_WHISPER", "x", "Thrall-Camelot") == false, "or kept in them too")
host:Set("whisperInChat", false)

thrall.input:SetText("sure")
thrall.input.scripts.OnEnterPressed(thrall.input)
check(TestSent[1] == "sure" and TestSent[2] == "WHISPER" and TestSent[4] == "Thrall-Camelot" and thrall.input:GetText() == "", "answering sends a whisper")
TestWhisper("CHAT_MSG_WHISPER_INFORM", "sure", "Thrall-Camelot")
check(thrall.bubbles[1]:GetPoint(1) == "BOTTOMRIGHT" and thrall.bubbles[2]:GetPoint(1) == "BOTTOMLEFT", "yours on the right, newest at the bottom")
check(thrall.bubbles[1]:GetWidth() < thrall.bubbles[2]:GetWidth(), "a short message gets a narrow bubble")
check(thrall.bubbles[2]:GetWidth() <= thrall.area:GetWidth() * 0.75 + 1, "a long one wraps at three quarters")
local saved = BazChatWhispers["p:thrall-camelot"].list
check(#saved == 2 and saved[2].me == true and not saved[1].me, "the conversation is kept")

-- Put away: waits above the chat window, flashes on a new message.
thrall.away.scripts.OnClick(thrall.away)
check(not thrall:IsShown() and Whispers.Docked()[1] == "p:thrall-camelot", "put away")
host:Set("fade", true)
Window:UpdateFade(2)
check(Window.FadeLevel() == 0, "a read whisper lets chat fade")
TestWhisper("CHAT_MSG_WHISPER", "ok see you then", "Thrall-Camelot")
Window:UpdateFade(0.05)
check(Window.FadeLevel() > 0 and Window.FadeLevel() < 1, "an unread whisper fades chat in")
Window:UpdateFade(2)
check(Window.FadeLevel() == 1, "chat stays visible while the tab flashes")
check(not thrall:IsShown() and Whispers.Flashing("p:thrall-camelot"), "a new message flashes its name")
-- Linking an item while typing in a whisper window.
Whispers:Open("p:thrall-camelot", true)
Window:UpdateFade(2)
check(Window.FadeLevel() == 0, "reading the last whisper lets chat fade again")
host:Set("fade", false)
check(thrall:IsShown() and #Whispers.Docked() == 0 and not Whispers.Flashing("p:thrall-camelot"), "opened from its name")
thrall.input.scripts.OnEditFocusGained(thrall.input)
ChatFrameUtil.InsertLink("[Arcanite Bar]")
check(thrall.input:GetText() == "[Arcanite Bar]", "shift-clicked links go to the whisper window")

-- In combat a new conversation waits instead of opening.
TestCombat = true
TestWhisper("CHAT_MSG_WHISPER", "inv pls", "Garrosh-Camelot")
TestCombat = false
local garrosh = Whispers:Window("p:garrosh-camelot")
check(not (garrosh and garrosh:IsShown()) and Whispers.Docked()[1] == "p:garrosh-camelot", "in combat it waits")

-- Battle.net friends: kept by BattleTag, answered through Battle.net.
TestWhisper("CHAT_MSG_BN_WHISPER", "hi!", "|Kq1|k", 7)
local jaina = Whispers:Window("bn:Jaina#1234")
check(jaina and jaina:IsShown() and jaina.TitleText:GetText() == "Jaina", "a friend's window")
jaina.input:SetText("hey you")
jaina.input.scripts.OnEnterPressed(jaina.input)
check(TestSent[2] == "BN" and TestSent[3] == 7, "answered through Battle.net")

-- /bazchat w Name starts one.
host:Command("w Varian")
check(Whispers:Window("p:varian") and Whispers:Window("p:varian"):IsShown(), "w Name opens a window")
-- The input boxes follow the chosen font size.
host:Set("fontSize", 17)
check(select(2, ChatFrame1EditBox:GetFont()) == 17, "chat box: chosen font size")
host:Set("fontSize", 13)
-- A line sent from the chat window's box is kept for the next session.
ChatFrame1EditBox:AddHistoryLine("/wave")
check(BazChatDB.typed and BazChatDB.typed[#BazChatDB.typed] == "/wave", "chat: typed line kept")
-- What's typed comes back with Up, kept with the conversation.
local varian = Whispers:Window("p:varian")
varian.input:SetText("For the Alliance")
varian.input.scripts.OnEnterPressed(varian.input)
check(BazChatWhispers["p:varian"].typed[1] == "For the Alliance", "whisper: typed line kept")
varian.input.scripts.OnArrowPressed(varian.input, "UP")
check(varian.input:GetText() == "For the Alliance", "whisper: Up brings it back")
varian.input.scripts.OnArrowPressed(varian.input, "DOWN")
check(varian.input:GetText() == "", "whisper: Down goes back to the new line")
-- /bazchat test: a pretend conversation waits as an unread tab, sends
-- nothing, and leaves nothing behind once closed.
local sentBefore = TestSent
host:Command("test")
local docked = Whispers.Docked()
check(docked[#docked] == "p:bazbot (test)" and Whispers.Flashing("p:bazbot (test)"), "test: an unread tab waits")
Whispers:Open("p:bazbot (test)", true)
local sample = Whispers:Window("p:bazbot (test)")
sample.input:SetText("hello")
sample.input.scripts.OnEnterPressed(sample.input)
check(TestSent == sentBefore, "test: nothing is sent")
Whispers:Close("p:bazbot (test)")
check(BazChatWhispers["p:bazbot (test)"] == nil, "test: nothing is kept")
Whispers:Forget()
check(next(BazChatWhispers) == nil and not thrall:IsShown(), "forgotten")
host:Set("whisperWindows", false)
check(#Whispers.Docked() == 0, "off: nothing waits")

host:Set("enabled", false)
check(TestPopup == "BAZCHAT_RELOAD" and TestCVars.showTimestamps == "%H:%M ", "off: reload asked, timestamps back")

check(BazChat.Skin and BazChat.Skin.Theme and BazChat.Skin.Theme.AutoFadeScrollBar, "settings pages keep their skin")
print("smoke test passed")
