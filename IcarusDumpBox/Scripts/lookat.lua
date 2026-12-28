-- Puts a box's label and type into the game's own panel, the one it shows when a player points
-- at a box from close by: the label goes before the box's name, and for an input or sorted box
-- the description says how the box works. Other boxes keep the game's texts.

local Tracker = require("tracker")
local UI = require("ui")

local LookAt = { log = function(_) end }

local CLASS = "UMG_TooltipInworld_C"
local UPDATE = "/Game/UI/Popups/UMG_TooltipInworld." .. CLASS .. ":UpdateToolTip"
local TYPE_NAME = { input = "INPUT BOX", sorted = "SORTED BOX" }
local HOW = {
    input = "Configured as an Input Box. Closing it sorts its items into nearby sorted boxes.",
    sorted = "Configured as a Sorted Box. Receives the items on its list from nearby input boxes.",
}
local HOW_MANUAL = "Configured as an Input Box. SORT NOW moves its items into nearby sorted boxes."

local valid, find = UI.valid, UI.find

Tracker.add("lookat", "/Script/UMG.UserWidget", CLASS, function(class) return class == CLASS end)

-- What is shown: { box, boxPath, panels = { [panel's path] = { title, description } } }
local shown = nil
local waiting, lateReports = nil, 0     -- a box without a panel yet: { boxPath, since }
local LATE_SECONDS, MAX_LATE_REPORTS = 0.5, 20
local hooked, missing = false, false
-- Going through the panels takes a moment and there can be many old ones, so not every frame.
local SEARCH_SECONDS = 0.1
local search = nil                      -- the last one: { boxPath, at }

function LookAt.onWorld()
    shown, waiting, missing, search = nil, nil, false, nil
    Tracker.clear("lookat")
    Tracker.seed("lookat")
end

-- The box the player points at, as the game sees it for its own "press to use" prompt.
function LookAt.target(pawn)
    -- The menu's character has no such field.
    local ok, actor = pcall(function() return pawn.CachedActiveInteractableHit.Actor:Get() end)
    return ok and valid(actor) and actor or nil
end

-- Capitals, as in the game's own titles. Also for letters such as ä and é.
local function upper(text)
    return (text:upper():gsub("\195([\160-\190])", function(c)
        return c ~= "\183" and "\195" .. string.char(c:byte() - 32) or nil
    end))
end

function LookAt.title(box, original)
    local name = box.label ~= "" and upper(box.label) or TYPE_NAME[box.type]
    return name and name .. " (" .. original .. ")" or original
end

function LookAt.description(box, original)
    if box.type == "input" and not box.auto then return HOW_MANUAL end
    return HOW[box.type] or original
end

-- line: { path, original, written, compose }. A text that isn't the one written last comes from the game.
local function refresh(line, box)
    local block = find(line.path)
    if not block then return end
    local text = block:GetText():ToString()
    if text ~= line.written then
        line.original = text
    end
    local wanted = line.compose(box, line.original)
    if text ~= wanted then block:SetText(FText(wanted)) end
    line.written = wanted
end

local function restore(line)
    local block = find(line.path)
    if block and line.written ~= line.original and block:GetText():ToString() == line.written then
        block:SetText(FText(line.original))
    end
end

local function each(lines, fn, ...)
    fn(lines.title, ...)
    fn(lines.description, ...)
end

function LookAt.hide()
    search = nil
    if not shown then return end
    local old = shown
    shown = nil
    for _, lines in pairs(old.panels) do each(lines, restore) end
end

-- The game's panels for a box, by path. The game makes a new panel now and then and leaves the
-- old ones in memory for a while, and all of them say they belong to the box the player points
-- at. Only one is on the screen, so each of them gets the label.
local function panelsFor(boxPath)
    local found, others = {}, {}
    Tracker.each("lookat", function(panel)
        local source = panel.ProjectionActor
        local item = valid(source) and source.CurrentItem or nil
        if not valid(item) then return end
        local path = UI.pathOf(item)
        if path == boxPath then found[UI.pathOf(panel)] = panel else others[#others + 1] = path end
    end)
    if not next(found) and not missing then
        missing = true
        LookAt.log(string.format("no game panel for a box yet: %d panels, for others: %s",
            Tracker.count("lookat"), table.concat(others, ", ")))
    end
    return found
end

-- Notes in the log when the game's panel for a box came late.
local function reportLate(boxPath, now)
    if waiting and waiting.boxPath == boxPath and now - waiting.since >= LATE_SECONDS and lateReports < MAX_LATE_REPORTS then
        lateReports = lateReports + 1
        LookAt.log(string.format("the game's panel for a box came after %.1f s, %d panels", now - waiting.since, Tracker.count("lookat")))
    end
    waiting = nil
end

-- Call every frame while the player points at a box. box: see Client.get.
function LookAt.show(boxPath, box)
    local now = os.clock()
    if search and search.boxPath == boxPath and now - search.at < SEARCH_SECONDS then return end
    search = { boxPath = boxPath, at = now }
    local panels = panelsFor(boxPath)
    if not next(panels) then
        if not waiting or waiting.boxPath ~= boxPath then waiting = { boxPath = boxPath, since = now } end
        LookAt.hide()
        search = { boxPath = boxPath, at = now }
        return
    end
    reportLate(boxPath, now)
    if not shown or shown.boxPath ~= boxPath then
        LookAt.hide()
        search = { boxPath = boxPath, at = now }
        shown = { boxPath = boxPath, panels = {} }
        if not LookAt.logged then LookAt.logged = true; LookAt.log("first box shown in the game's panel") end
    end
    shown.box = box
    for path in pairs(shown.panels) do if not panels[path] then shown.panels[path] = nil end end
    for path, panel in pairs(panels) do
        local lines = shown.panels[path]
        if not lines then
            lines = {
                title = { path = UI.pathOf(panel.Name), compose = LookAt.title },
                description = { path = UI.pathOf(panel.Description), compose = LookAt.description },
            }
            shown.panels[path] = lines
        end
        each(lines, refresh, box)
    end
end

-- The game writes its own texts again now and then. Right after that, ours go back in, so
-- they don't flicker. The panel's class is loaded with the first map, so keep trying.
function LookAt.start()
    if hooked or not valid(StaticFindObject(UPDATE)) then return end
    hooked = true
    RegisterHook(UPDATE, function(context)
        if not shown then return end
        local ok, err = pcall(function()
            local lines = shown.panels[UI.pathOf(context:get())]
            if lines then each(lines, refresh, shown.box) end
        end)
        if not ok and err ~= LookAt.lastError then LookAt.lastError = err; LookAt.log("error: " .. tostring(err)) end
    end)
    LookAt.log("ready for the game's panel")
end

return LookAt
