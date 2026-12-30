-- The window title names the file and says when its text is not saved: "notes.txt (not saved) – micro".
-- kitty reads it when the window is closed (~/.config/kitty/unsaved.py), and so does the list of open windows at logout.
local micro = import("micro")
local os = import("os")

local last = ""

local function name(buf)
    return (buf:GetName():gsub("^.*/", ""))
end

local function show()
    local names, seen, more, tabs = "", {}, 0, micro.Tabs().List
    for t = 1, #tabs do
        local panes = tabs[t].Panes
        for p = 1, #panes do
            local ok, buf = pcall(function() return panes[p].Buf end) -- a terminal pane has none
            if ok and buf and buf:Modified() and not seen[buf:GetName()] then -- one file in two panes counts once
                seen[buf:GetName()] = true
                if names == "" then names = name(buf) else more = more + 1 end
            end
        end
    end
    local title
    if names ~= "" then
        title = names .. (more > 0 and " and " .. more .. " more" or "") .. " (not saved) – micro"
    else
        local pane = micro.CurPane()
        title = (pane and pane.Buf and name(pane.Buf) or "") .. " – micro"
    end
    title = title:gsub("%c", " ")
    if title == last then return end
    last = title
    local tty = io.open("/dev/tty", "w")
    if tty then
        tty:write("\27]2;" .. title .. "\27\\")
        tty:close()
    end
end

-- only in a window of kitty of its own, not on the text console and not inside tmux
if os.Getenv("KITTY_WINDOW_ID") ~= "" and os.Getenv("TMUX") == "" then
    function onAnyEvent() pcall(show) end
    function postinit() pcall(show) end
end
