-- Puts a box's label and type into the game's own panel, the one it shows when a player points
-- at a box from close by: the label goes before the box's name, and for an input or sorted box
-- the description says how the box works. Other boxes keep the game's texts.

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

-- The game makes and deletes panels all the time, and looking up a deleted one freezes the game for
-- about 50 ms. So no list of panels is kept. The game's own part that shows them, its projection,
-- stays for as long as the world and knows its panel. Until that is found, and in case it names
-- another panel, the newest panel is used too.
local projection, newest = nil, nil     -- paths

-- What is shown: { box, boxPath, panels = { [panel's path] = { title, description } } }
local shown = nil
local nextShow = 0
local waiting, lateReports = nil, 0     -- since when a box has no panel yet
local SHOW_SECONDS = 0.1
local LATE_SECONDS, MAX_LATE_REPORTS = 0.5, 20
local hooked = false
local noted = {}

local function noteOnce(message)
    if not noted[message] then noted[message] = true; LookAt.log(message) end
end

local function isPanel(widget) return widget:GetClass():GetFName():ToString() == CLASS end

pcall(NotifyOnNewObject, "/Script/UMG.UserWidget", function(widget)
    pcall(function()
        if not isPanel(widget) then return end
        local path = UI.pathOf(widget)
        if not path:find("Default__", 1, true) then newest = path end
    end)
end)

function LookAt.onWorld()
    shown, waiting, projection, newest = nil, nil, nil, nil
    for _, panel in ipairs(FindAllOf(CLASS) or {}) do
        if valid(panel) then newest = UI.pathOf(panel) end
    end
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

-- line: { original, written, compose }. A text that isn't the one written last comes from the game.
local function refresh(line, block, box)
    local text = block:GetText():ToString()
    if text ~= line.written then
        line.original = text
    end
    local wanted = line.compose(box, line.original)
    if text ~= wanted then block:SetText(FText(wanted)) end
    line.written = wanted
end

local function restore(line, block)
    if line.written ~= line.original and block:GetText():ToString() == line.written then
        block:SetText(FText(line.original))
    end
end

-- The path of the thing a panel is about, or nil.
local function subject(panel)
    local source = panel.ProjectionActor
    local item = valid(source) and source.CurrentItem or nil
    return valid(item) and UI.pathOf(item) or nil
end

-- The panels that can be on the screen now, by path: the projection's, and the newest one.
local function panels()
    local list = {}
    local source = find(projection)
    if not source then projection = nil end
    local panel = source and source.Widget
    if valid(panel) and isPanel(panel) then list[UI.pathOf(panel)] = panel end
    if newest and not list[newest] then
        local other = find(newest)
        if other then
            list[newest] = other
            noteOnce(source and "the newest panel isn't the projection's" or "using the newest panel")
        else
            newest = nil
        end
    elseif newest then
        noteOnce("the projection knows its panel")
    end
    return list
end

local function write(path, panel)
    local lines = shown.panels[path]
    if not lines then
        lines = { title = { compose = LookAt.title }, description = { compose = LookAt.description } }
        shown.panels[path] = lines
    end
    refresh(lines.title, panel.Name, shown.box)
    refresh(lines.description, panel.Description, shown.box)
end

function LookAt.hide()
    if not shown then return end
    local old = shown
    shown, waiting = nil, nil
    if not next(old.panels) then return end
    for path, panel in pairs(panels()) do
        local lines = old.panels[path]
        if lines then
            restore(lines.title, panel.Name)
            restore(lines.description, panel.Description)
        end
    end
end

-- Notes in the log when the game's panel for a box came late.
local function reportLate(now)
    if waiting and now - waiting >= LATE_SECONDS and lateReports < MAX_LATE_REPORTS then
        lateReports = lateReports + 1
        LookAt.log(string.format("the game's panel for a box came after %.1f s", now - waiting))
    end
    waiting = nil
end

-- Call every frame while the player points at a box. box: see Client.get.
function LookAt.show(boxPath, box)
    local now = os.clock()
    if shown and shown.boxPath ~= boxPath then LookAt.hide() end
    if not shown then
        shown, nextShow = { boxPath = boxPath, panels = {} }, 0
    end
    shown.box = box
    if now < nextShow then return end
    nextShow = now + SHOW_SECONDS
    local found = false
    for path, panel in pairs(panels()) do
        if subject(panel) == boxPath then
            found, projection = true, UI.pathOf(panel.ProjectionActor)
            write(path, panel)
        else
            shown.panels[path] = nil
        end
    end
    if found then
        reportLate(now)
        noteOnce("first box shown in the game's panel")
    else
        waiting = waiting or now
    end
end

-- The game writes its own texts again now and then. Right after that, ours go back in, so
-- they don't flicker. The panel's class is loaded with the first map, so keep trying.
function LookAt.start()
    if hooked or not valid(StaticFindObject(UPDATE)) then return end
    hooked = true
    RegisterHook(UPDATE, function(context)
        local ok, err = pcall(function()
            local panel = context:get()
            newest = UI.pathOf(panel)
            if shown and subject(panel) == shown.boxPath then write(newest, panel) end
        end)
        if not ok and err ~= LookAt.lastError then LookAt.lastError = err; LookAt.log("error: " .. tostring(err)) end
    end)
    LookAt.log("ready for the game's panel")
end

return LookAt
