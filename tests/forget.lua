-- Use the settings page's confirmed action. Drive inputs through their
-- actual Enter and arrow callbacks, including the native history pass.
local host, whispers = BazChat, BazChat.Whispers
local errors, count = {}, 0
local function Expect(ok, why)
    count = count + 1
    if not ok then errors[#errors + 1] = why end
end
local function Send(box, text)
    box:SetText(text)
    box:GetScript("OnEnterPressed")(box)
end
local function Up(box)
    local native = box.nativeHistory or {}
    if native[#native] then box:SetText(native[#native]) end
    box:GetScript("OnArrowPressed")(box, "UP")
    return box:GetText()
end

host:Set("enabled", true)
host:Set("whisperWindows", true)
host:Set("history", true)
local forget = host._optionsTables["BazChat-General"].func().args.forgetWhispers
assert(forget.confirm and not forget.disabled() and forget.func, "missing Forget action")

local key = "p:thrall-camelot"
local bnKey = "bn:Jaina#1234"
local chat = ChatFrame1EditBox
chat:AddHistoryLine("/wave")
chat:AddHistoryLine("/g sure")
chat:SetText("unrelated draft")
local mainList = BazChatDB.typed
local mainHistory = BazChatHistory
local mainCount = #mainList
local nativeCount = #chat.nativeHistory

TestWhisper("CHAT_MSG_WHISPER", "ready?", "Thrall-Camelot")
local win = whispers:Window(key)
local input = win.input
Send(input, "sure")
TestWhisper("CHAT_MSG_WHISPER_INFORM", "sure", "Thrall-Camelot")
local oldList = input.bazRecall
Expect(Up(input) == "sure", "normal Up before Forget")
input:SetText("unfinished reply")
input.bazDraft, input.bazRecallAt = "another draft", 1
input:SetFocus()
input:GetScript("OnEditFocusGained")(input)

TestWhisper("CHAT_MSG_BN_WHISPER", "hi", "|Kq1|k", 7)
local bn = whispers:Window(bnKey)
Send(bn.input, "a private answer")
whispers:Close(bnKey)
host:Command("w Varian")
local away = whispers:Window("p:varian")
Send(away.input, "old reply")
whispers:PutAway("p:varian", true)
TestCombat = true
TestWhisper("CHAT_MSG_WHISPER", "still waiting", "Waiting-Realm")
TestCombat = false
assert(whispers.Flashing("p:waiting-realm") and not whispers:Window("p:waiting-realm"))

forget.func()
Expect(next(BazChatWhispers) == nil and not win:IsShown(), "no saved conversations or open windows")
Expect(#whispers.Docked() == 0 and not whispers.Flashing("p:waiting-realm")
    and not whispers.Flashing("p:varian"), "clear waiting tabs even without a window")
Expect(not whispers.focused and not input:HasFocus(), "release focus")
Expect(input:GetText() == "" and not input.bazDraft and not input.bazRecallAt, "clear drafts and recall cursor")
Expect(#oldList == 0 and #(input.nativeHistory or {}) == 0, "clear both recall buffers")
Expect(not win.bubbles[1]:IsShown() and win.bubbles[1].text:GetText() == "", "clear pooled bubble text")
Expect(BazChatDB.typed == mainList and #mainList == mainCount and mainList[mainCount] == "/g sure"
    and mainList[mainCount - 1] == "/wave" and chat:GetText() == "unrelated draft", "preserve unrelated chat recall")
Expect(BazChatHistory == mainHistory and #chat.nativeHistory == nativeCount, "preserve tabs and native main history")
host:Command("w Thrall-Camelot")
local reused = whispers:Window(key).input
Expect(Up(reused) == "", "reopening and pressing Up cannot restore a forgotten whisper")
TestWhisper("CHAT_MSG_BN_WHISPER", "new", "|Kq1|k", 7)
Expect(Up(whispers:Window(bnKey).input) == "", "closed Battle.net input is clean")
host:Command("w Varian")
Expect(Up(whispers:Window("p:varian").input) == "", "put-away input is clean")
Send(reused, "new answer")
local current = BazChatWhispers[key].typed
Expect(current and current ~= oldList and #current == 1 and current[1] == "new answer",
    "fresh recall is attached to the new saved conversation")
Expect(Up(reused) == "new answer" and Up(reused) == "new answer", "new recall cannot reach the old list")
whispers:Close(key)
host:Command("w Thrall-Camelot")
Expect(Up(whispers:Window(key).input) == "new answer", "ordinary close still keeps new replies")

-- Never depend on a working native purge to keep private lines private.
local noClear = whispers:Window(key).input
noClear.ClearHistory = false
Send(noClear, "private without clear")
Expect(#(noClear.nativeHistory or {}) == 0, "do not mirror private replies in native history")
noClear:AddHistoryLine("legacy native line")
forget.func()
host:Command("w Thrall-Camelot")
Expect(Up(whispers:Window(key).input) == "", "client without ClearHistory")
local denied = whispers:Window(key).input
denied.ClearHistory = function() error("native purge unavailable") end
Send(denied, "private before blocked clear")
denied:AddHistoryLine("older native message")
forget.func()
host:Command("w Thrall-Camelot")
Expect(Up(whispers:Window(key).input) == "", "unavailable native clear must not break Forget")
forget.func()
forget.func()
Expect(next(BazChatWhispers) == nil and #whispers.Docked() == 0, "repeated Forget is safe")
-- Simulate a previous login, before this contact has a window.
BazChatWhispers["p:legacy"] = {
    name = "Legacy", list = { { t = 500, text = "last session", me = true } },
    typed = { "first line", "last session" },
}
host:Command("w Legacy")
local legacy = whispers:Window("p:legacy").input
Expect(Up(legacy) == "last session", "existing saved recall works before Forget")
legacy:AddHistoryLine("native only")
forget.func()
host:Command("w Legacy")
Expect(Up(whispers:Window("p:legacy").input) == "", "clear older saved and native-only input")
Send(legacy, "one")
Send(legacy, "two")
legacy:SetText("draft")
legacy:GetScript("OnArrowPressed")(legacy, "UP")
Expect(legacy:GetText() == "two", "one arrow hook after reuse")
legacy:GetScript("OnArrowPressed")(legacy, "DOWN")
Expect(legacy:GetText() == "draft", "Down restores only the new draft")
forget.func()
Expect(Up(chat) == "/g sure", "main chat still recalls a command with similar text")
assert(#errors == 0, "whisper regressions: " .. table.concat(errors, ", "))
print("whisper forget checks passed: " .. count)
