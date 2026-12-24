-- SPDX-License-Identifier: MIT
local host = BazChat

-- **words** show in gold; {setting:key} is a setting's name, read from
-- the settings so it always matches.
host:RegisterUserGuide(host.name, {
    title = "BazChat",
    intro = "Chat in a window of its own: times in a column, short channel names, copying, fading, whisper windows, and chat that's still there after a reload.",
    pages = {
        { title = "Getting started", blocks = {
            { type = "paragraph", text = "BazChat takes the place of the game's chat window. Your chat windows become BazChat's tabs, and the game's input box sits at the bottom: press Enter to type, and slash commands work as always." },
            { type = "note", style = "info", text = "The game's chat keeps running out of sight, so every channel, whisper, link and chat addon works just as before." },
            { type = "h3", text = "Tabs" },
            { type = "list", items = {
                "**Click** a tab to show it. A tab turns white when something new arrives in it.",
                "**Right-click** a tab for the game's own options: what it shows, text size, rename and close.",
                "**Drag** a tab left or right to move it. The others slide out of the way, and the order is kept.",
                "**+** after the tabs makes a new one. Name it, then right-click it to choose what it shows.",
            } },
            { type = "h3", text = "Moving and sizing" },
            { type = "paragraph", text = "Drag the empty part of the tab bar to move the window, and the top-right corner to resize it. The input line stays where it is while the window grows up and to the right." },
            { type = "note", style = "tip", text = "{setting:locked} on the General page stops it moving or resizing by accident. Shift-drag the tab bar to move while locked. Drag tabs normally to reorder them." },
        } },
        { title = "Looks and size", blocks = {
            { type = "table", columns = { "Look", "What it is" }, rows = {
                { "Game frame", "The game's own window frame. The default." },
                { "Copper border", "A slim copper edge and dark glass, like the other Baz addons." },
                { "Minimal", "Just the text. The tabs and background show while you point at chat." },
            } },
            { type = "paragraph", text = "{setting:bgOpacity} sets how see-through the window is behind the text." },
            { type = "paragraph", text = "The window's height is counted in lines, so the top line is never cut in half. {setting:lines} sets how many, and dragging the corner snaps to whole lines." },
            { type = "list", items = {
                "{setting:width}, {setting:fontFace} and {setting:fontSize} are on the Size and text page.",
                "{setting:lineSpacing} adds room under each line; the window grows to keep the same number of lines.",
            } },
        } },
        { title = "Messages", blocks = {
            { type = "paragraph", text = "Each message's time sits in a column of its own, so messages and their wrapped lines all start in the same place. {setting:timestamps} picks the style, or none." },
            { type = "note", style = "info", text = "BazChat turns off the game's own timestamps while it shows its own, and puts them back if you switch BazChat off." },
            { type = "table", columns = { "In the game's chat", "With {setting:shortChannels}" }, rows = {
                { "[2. Trade - City]", "[T]" },
                { "[Guild]", "[G]" },
                { "[Party]", "[P]" },
            } },
            { type = "paragraph", text = "Short names are still links: click one to reply in that channel." },
            { type = "h3", text = "Keeping chat" },
            { type = "paragraph", text = "{setting:history} brings each tab's recent chat back after a reload or logging in, for each character. {setting:historyLines} sets how much." },
        } },
        { title = "Copying", blocks = {
            { type = "paragraph", text = "The game won't let you select chat text, so BazChat opens it in a box you can select from." },
            { type = "list", items = {
                "**Copy** on the tab bar, or **/bazchat copy**, copies the whole tab.",
                "**Click a message's time** to copy just that message.",
            } },
            { type = "note", style = "tip", text = "The text opens already selected: press **Ctrl+C**, then Escape to close." },
            { type = "note", style = "warning", text = "Some messages in instances and combat reach addons hidden. They show normally but can't be copied or kept after a reload." },
        } },
        { title = "Fading", blocks = {
            { type = "table", columns = { "Setting", "What fades" }, rows = {
                { "{setting:fade}", "The frame, tabs and background, a moment after you stop pointing at chat. The messages stay." },
                { "{setting:fadeMessages}", "Each message, a while after it arrives ({setting:fadeAfter} sets how long)." },
            } },
            { type = "paragraph", text = "Point at chat and everything fades back in, then out again together when you move away." },
            { type = "note", style = "tip", text = "Typing doesn't bring the frame back, so the screen stays clear while you talk. Typing or scrolling up does show faded messages again." },
        } },
        { title = "Whisper windows", blocks = {
            { type = "lead", text = "Each whisper conversation in a small window of its own, with message bubbles." },
            { type = "paragraph", text = "Turn on {setting:whisperWindows} on the Whispers page. Your messages are blue bubbles on the right, theirs are gray on the left, and the time sits under each run of messages. Type in the box at the bottom and press Enter to answer." },
            { type = "list", items = {
                "A new whisper opens its window. With {setting:whisperPopup} off, it waits as a name above the chat window instead.",
                "**-** puts a window away: its name waits above the chat window and flashes when something new arrives. Click the name to open it, right-click to close it.",
                "Drag a window by its edge to move it and by its corner to resize it. Each conversation remembers where you put it.",
                "Battle.net friends get windows too.",
                "**Shift-click** an item while typing in a whisper window to link it there.",
            } },
            { type = "note", style = "info", text = "In combat, new whispers always wait as names, so a window never pops up in the middle of a fight." },
            { type = "paragraph", text = "Whispers stay out of the chat tabs while windows are on, unless you turn on {setting:whisperInChat}. Conversations are kept for each character while Keep chat after a reload is on; {setting:forgetWhispers} clears them." },
        } },
        { title = "Scrolling", blocks = {
            { type = "list", items = {
                "**Mouse wheel** scrolls a message at a time. Hold Shift to jump to the top or bottom.",
                "While you're scrolled up, a small arrow shows at the bottom right with how many messages came in meanwhile. Click it to jump back to the newest.",
                "Item, spell and quest links show their tooltip when you point at them, and work on a click as in the game's chat.",
            } },
        } },
        { title = "Commands", blocks = {
            { type = "table", columns = { "Command", "What it does" }, rows = {
                { "/bazchat or /bchat", "Open settings" },
                { "/bazchat copy", "Copy the tab you're looking at" },
                { "/bazchat w Name", "Open a whisper window to Name" },
                { "/bazchat errors", "Error reports to copy and send in" },
            } },
            { type = "note", style = "warning", text = "{setting:enabled} on the General page switches back to the game's chat window. It takes effect after a reload." },
        } },
    },
})
