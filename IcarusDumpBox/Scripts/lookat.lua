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

local shown = nil               -- { box, panel, title, description }: which box is shown where, and the texts
local hooked, rewrites, missing = false, 0, false

function LookAt.onWorld()
    shown, missing = nil, false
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
        if line.written then rewrites = rewrites + 1 end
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

function LookAt.hide()
    if not shown then return end
    local old = shown
    shown = nil
    restore(old.title)
    restore(old.description)
end

-- The game's panel for a box, or nil while there is none.
local function panelFor(boxPath)
    local found, others = nil, {}
    Tracker.each("lookat", function(panel)
        local source = panel.ProjectionActor
        local item = valid(source) and source.CurrentItem or nil
        if not valid(item) then return end
        local path = UI.pathOf(item)
        if path == boxPath then found = found or panel else others[#others + 1] = path end
    end)
    if not found and not missing then
        missing = true
        LookAt.log(string.format("no game panel for a box yet: %d panels, for others: %s",
            Tracker.count("lookat"), table.concat(others, ", ")))
    end
    return found
end

-- Call every frame while the player points at a box. box: see Client.get.
function LookAt.show(boxPath, box)
    local panel = panelFor(boxPath)
    if not panel then return LookAt.hide() end
    local panelPath = UI.pathOf(panel)
    if not shown or shown.boxPath ~= boxPath or shown.panel ~= panelPath then
        LookAt.hide()
        shown = {
            boxPath = boxPath, panel = panelPath,
            title = { path = UI.pathOf(panel.Name), compose = LookAt.title },
            description = { path = UI.pathOf(panel.Description), compose = LookAt.description },
        }
        if not LookAt.logged then LookAt.logged = true; LookAt.log("first box shown in the game's panel") end
    end
    shown.box = box
    refresh(shown.title, box)
    refresh(shown.description, box)
end

-- The game writes its own texts again now and then. Right after that, ours go back in, so
-- they don't flicker. The panel's class is loaded with the first map, so keep trying.
function LookAt.start()
    if hooked or not valid(StaticFindObject(UPDATE)) then return end
    hooked = true
    RegisterHook(UPDATE, function(context)
        if not shown then return end
        local ok, err = pcall(function()
            if UI.pathOf(context:get()) ~= shown.panel then return end
            refresh(shown.title, shown.box)
            refresh(shown.description, shown.box)
        end)
        if not ok and err ~= LookAt.lastError then LookAt.lastError = err; LookAt.log("error: " .. tostring(err)) end
    end)
    LookAt.log("ready for the game's panel")
end

return LookAt
