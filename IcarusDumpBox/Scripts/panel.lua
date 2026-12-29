-- Adds the box settings to the game's own container window: the label, the box type, and what
-- goes with the type.
-- Widgets are kept by path only, because the game frees its windows when it likes.

local Tracker = require("tracker")
local UI = require("ui")
local Box = require("box")
local Items = require("items")

local Panel = { log = function(_) end }

local CLASS = "UMG_Chest_C"     -- not its child for containers that only give items
local TYPES = { { "normal", "NORMAL CONTAINER" }, { "input", "INPUT BOX" }, { "sorted", "SORTED BOX" } }
local UNLABELED = "Unlabeled box. Click to name it."
local LOADING = "Loading..."
local NO_SERVER = "This server doesn't have the box mod, so nothing can be set."
local EMPTY_LIST = "Receives nothing yet. Put in one of each item it should receive."
local LABEL_SIZE, BUTTON_SIZE, SMALL_SIZE = 16, 13, 12
local ICON_SIZE = 26
local LIST_HEIGHT = 70          -- two lines of items; more can be scrolled to
local CLIP_TO_BOUNDS = 1
local MAX_DEPTH = 60            -- only a stop for the unexpected
local USER_SCALE = 6            -- EStretch::UserSpecified

local valid, pad, find = UI.valid, UI.pad, UI.find

Tracker.add("chest", "/Script/UMG.UserWidget", CLASS, function(class) return class == CLASS end)

local panels = {}               -- by window path: the paths of what was added
local broken = {}               -- windows where adding failed
local loose = {}                -- windows that are not attached, by path: since when
local LOOSE_SECONDS = 20        -- the game makes a new window each time, so these don't come back

function Panel.onWorld()
    panels, broken, loose = {}, {}, {}
    Tracker.clear("chest")
    Tracker.seed("chest")
end

local function className(o) return o:GetClass():GetFName():ToString() end

-- The widget around a widget, also when that is another user widget. nil at the top.
local function around(w)
    local parent = w:GetParent()
    if valid(parent) then return parent end
    local tree = w:GetOuter()
    local owner = valid(tree) and tree:GetOuter() or nil
    return valid(owner) and className(tree) == "WidgetTree" and owner or nil
end

local function inViewport(w)
    local ok, yes = pcall(function() return w:IsInViewport() end)   -- only user widgets have it
    return ok and yes
end

-- shown: the widget is on screen, so it and everything around it is visible.
-- attached: it is part of the game's screens, visible or not. The game deletes the others soon.
local function state(w)
    local visible = true
    for _ = 1, MAX_DEPTH do
        if not w then return false, false end
        visible = visible and w:IsVisible()
        if inViewport(w) then return visible, true end
        w = around(w)
    end
    return false, true
end

-- How much the game shrinks or enlarges what is inside a widget. Some of its screens are made
-- at double size and drawn at half.
local function scaleOf(w)
    local scale, names = 1, {}
    for _ = 1, MAX_DEPTH do
        if not w then break end
        names[#names + 1] = className(w)
        pcall(function() scale = scale * w.RenderTransform.Scale.Y end)
        if names[#names] == "ScaleBox" then
            pcall(function() if w.Stretch == USER_SCALE then scale = scale * w.UserSpecifiedScale end end)
        end
        if inViewport(w) then break end
        w = around(w)
    end
    Panel.log(string.format("container window: scale %.2f, %s", scale, table.concat(names, " < ")))
    return (scale > 0.2 and scale < 5) and scale or 1
end

-- What an input box has under its label and type.
local function inputRow(tree, size, s)
    local line = UI.construct("HorizontalBox", tree)
    local autoWidget, auto = UI.option(tree, "SORT WHEN I CLOSE THIS BOX", size(SMALL_SIZE), s)
    local status = UI.label(tree, "", "body", size(SMALL_SIZE), UI.MUTED)
    local sortWidget, sort = UI.button(tree, "SORT NOW", size(BUTTON_SIZE), s)
    UI.addTo(line, autoWidget)
    UI.addTo(line, status, pad(18 * s, 0, 10 * s, 0), true)
    UI.addTo(line, sortWidget)
    return line, { auto = auto, sort = sort, status = UI.pathOf(status) }
end

-- What a sorted box has there: the items it receives, and whether it is a catch-all.
local function sortedRow(tree, size, s)
    local line = UI.construct("HorizontalBox", tree)
    local items = UI.construct("WrapBox", tree)
    items:SetInnerSlotPadding({ X = 5 * s, Y = 4 * s })
    local scroll = UI.construct("ScrollBox", tree)
    scroll:AddChild(items)
    local area = UI.construct("SizeBox", tree)
    area:SetMaxDesiredHeight(LIST_HEIGHT * s)
    area:AddChild(scroll)
    local restWidget, rest = UI.option(tree, "CATCH-ALL FOR LEFTOVER ITEMS", size(SMALL_SIZE), s)
    UI.addTo(line, area, pad(0, 0, 14 * s, 0), true)
    UI.addTo(line, restWidget)
    return line, { rest = rest, items = UI.pathOf(items), tree = UI.pathOf(tree), size = size(SMALL_SIZE), s = s }
end

local function add(screen)
    local column, tree = screen.InventoryVertBox, screen.WidgetTree
    if not valid(column) or not valid(tree) then error("the window has no column to add to") end
    local s = 1 / scaleOf(column)
    local function size(n) return math.floor(n * s + 0.5) end

    local message = UI.label(tree, LOADING, "body", size(LABEL_SIZE), UI.MUTED)
    local field = UI.field(tree, UNLABELED, size(LABEL_SIZE))
    field:SetClipping(CLIP_TO_BOUNDS)
    local top = UI.construct("HorizontalBox", tree)
    UI.addTo(top, UI.block(tree, UI.ROW, pad(10 * s, 4 * s, 10 * s, 4 * s), field), pad(0, 0, 8 * s, 0), true)
    local types = {}
    for _, t in ipairs(TYPES) do
        local widget, button = UI.button(tree, t[2], size(BUTTON_SIZE), s)
        UI.addTo(top, widget, pad(4 * s, 0, 0, 0))
        types[t[1]] = button
    end

    local content = UI.construct("VerticalBox", tree)
    content:AddChildToVerticalBox(message)
    content:AddChildToVerticalBox(top)
    local inputLine, input = inputRow(tree, size, s)
    local sortedLine, sorted = sortedRow(tree, size, s)
    for _, line in ipairs({ inputLine, sortedLine }) do
        content:AddChildToVerticalBox(line):SetPadding(pad(0, 7 * s, 0, 0))
    end
    for _, w in ipairs({ top, inputLine, sortedLine }) do w:SetVisibility(UI.COLLAPSED) end
    local panel = UI.block(tree, UI.BACK, pad(12 * s, 8 * s, 12 * s, 8 * s), content)
    column:AddChildToVerticalBox(panel):SetPadding(pad(0, 8 * s, 0, 0))
    Panel.log("box settings added")
    return {
        root = UI.pathOf(panel), message = UI.pathOf(message), top = UI.pathOf(top), field = UI.pathOf(field),
        types = types, input = input, sorted = sorted,
        inputLine = UI.pathOf(inputLine), sortedLine = UI.pathOf(sortedLine), seen = {},
    }
end

-- The open container window with settings in it: { path, actor, panel }, or nil.
function Panel.open()
    local open, now = nil, os.clock()
    Tracker.each("chest", function(screen)
        local shown, attached = state(screen)
        if shown then open = open or screen end
        local path = not attached and UI.pathOf(screen)
        if path then
            loose[path] = loose[path] or now
            if now - loose[path] >= LOOSE_SECONDS then
                Tracker.forget("chest", path)
                loose[path], panels[path], broken[path] = nil, nil, nil
            end
        elseif next(loose) then
            loose[UI.pathOf(screen)] = nil
        end
    end)
    if not open then return nil end
    local actor, path = open.LinkedActor, UI.pathOf(open)
    local usable = valid(actor) and Box.is(actor)
    local panel = panels[path]
    local root = panel and find(panel.root)
    if root and panel.usable ~= usable then
        panel.usable = usable
        root:SetVisibility(usable and UI.VISIBLE or UI.COLLAPSED)
    end
    if not usable or broken[path] then return nil end
    if not root then
        local ok, result = pcall(add, open)
        if not ok then
            broken[path] = true
            Panel.log("could not add the box settings: " .. tostring(result))
            return nil
        end
        result.usable = true
        panels[path], panel = result, result
    end
    return { path = path, actor = actor, panel = panel }
end

-- Sets a text or a visibility only when it changes. seen: what was set last, by path.
local function setText(panel, path, str)
    local text = panel.seen[path] ~= str and find(path)
    if text then panel.seen[path] = str; text:SetText(FText(str)) end
end

local function setShown(panel, path, show)
    local widget = panel.seen[path] ~= show and find(path)
    if widget then panel.seen[path] = show; widget:SetVisibility(show and UI.VISIBLE or UI.COLLAPSED) end
end

local function resultText(result)
    if result == "waiting" then return "Only the type changed. SORT NOW moves what is already in here." end
    if result == "stopped" then return "Sorting stopped. UE4SS.log says why." end
    local moved, stayed = result:match("^(%d+),(%d+)$")
    if not moved then return "Goes to sorted boxes within 30 m." end
    return string.format("Last sort: %s %s moved, %s stayed", moved, moved == "1" and "stack" or "stacks", stayed)
end

local function iconOf(tree, item, s)
    local image = UI.construct("Image", tree)
    if not Items.showIcon(image, item) then return nil end
    local area = UI.construct("SizeBox", tree)
    area:SetWidthOverride(ICON_SIZE * s)
    area:SetHeightOverride(ICON_SIZE * s)
    area:AddChild(image)
    return area
end

-- Shows the items a sorted box receives, each a button that takes it off the list.
local function showItems(sorted, items)
    local list = table.concat(items, "|")
    if sorted.list == list then return end
    local holder, tree = find(sorted.items), find(sorted.tree)
    if not (holder and tree) then return end
    sorted.list, sorted.buttons = list, {}
    holder:ClearChildren()
    if #items == 0 then
        holder:AddChildToWrapBox(UI.label(tree, EMPTY_LIST, "body", sorted.size, UI.MUTED))
    end
    for i, item in ipairs(items) do
        local widget, button = UI.button(tree, Items.name(item) .. "  ×", sorted.size, sorted.s,
            iconOf(tree, item, sorted.s))
        holder:AddChildToWrapBox(widget)
        sorted.buttons[i] = { item = item, button = button }
    end
end

-- While the player types, the field is theirs: nothing else writes to it.
-- Returns the text they are typing, or nil.
function Panel.typing(open)
    local field = find(open.panel.field)
    if not field or not field:HasKeyboardFocus() then return nil end
    open.panel.seen[open.panel.field] = nil
    return field:GetText():ToString()
end

-- Shows a box: see Client.get. box: nil while the server has not answered.
-- keepLabel: leave the label field alone.
-- Returns a list of what the player clicked: { verb, value }.
function Panel.update(open, box, noServer, keepLabel)
    local panel, clicks = open.panel, {}
    setShown(panel, panel.message, box == nil)
    setShown(panel, panel.top, box ~= nil)
    setShown(panel, panel.inputLine, box ~= nil and box.type == "input")
    setShown(panel, panel.sortedLine, box ~= nil and box.type == "sorted")
    if not box then
        setText(panel, panel.message, noServer and NO_SERVER or LOADING)
        return clicks
    end
    if not keepLabel then setText(panel, panel.field, box.label) end
    for name, button in pairs(panel.types) do
        if UI.clicked(button) then clicks[#clicks + 1] = { "type", name } end
        UI.paint(button, name == box.type)
    end
    if box.type == "input" then
        local input = panel.input
        if UI.clicked(input.auto) then clicks[#clicks + 1] = { "auto", box.auto and "off" or "on" } end
        if UI.clicked(input.sort) then clicks[#clicks + 1] = { "sort" } end
        UI.paintOption(input.auto, box.auto)
        UI.paint(input.sort, false)
        setText(panel, input.status, resultText(box.result))
    elseif box.type == "sorted" then
        local sorted = panel.sorted
        showItems(sorted, box.items)
        for _, b in ipairs(sorted.buttons or {}) do
            if UI.clicked(b.button) then clicks[#clicks + 1] = { "drop", b.item } end
            UI.paint(b.button, false)
        end
        if UI.clicked(sorted.rest) then clicks[#clicks + 1] = { "rest", box.rest and "off" or "on" } end
        UI.paintOption(sorted.rest, box.rest)
    end
    return clicks
end

return Panel
