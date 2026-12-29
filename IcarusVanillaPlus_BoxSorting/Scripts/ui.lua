-- Small helpers for building widgets in the style of the game's own panels.

local Fonts = require("fonts")

local UI = { log = function(_) end }

function UI.valid(o) return o ~= nil and o.IsValid ~= nil and o:IsValid() end
local valid = UI.valid

local function linear(v)
    v = v / 255
    return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
end
function UI.color(r, g, b, a) return { R = linear(r), G = linear(g), B = linear(b), A = a or 1 } end

UI.AMBER, UI.INK = UI.color(252, 184, 38), UI.color(20, 18, 14)
UI.BACK, UI.ROW, UI.HOVER = UI.color(20, 20, 20, 0.94), UI.color(48, 48, 46), UI.color(74, 74, 68)
UI.CLEAR = UI.color(0, 0, 0, 0)
UI.CREAM, UI.MUTED = UI.color(222, 224, 190), UI.color(150, 150, 130)

UI.VISIBLE, UI.COLLAPSED = 0, 1                     -- ESlateVisibility
UI.CENTER = 2                                       -- EVerticalAlignment and EHorizontalAlignment
UI.FILL = { Value = 1, SizeRule = 1 }

local SLOW_MS, MAX_SLOW_NOTES, slowNotes = 5, 200, 0

local count = 0
function UI.construct(class, outer)
    count = count + 1
    local cls = StaticFindObject("/Script/UMG." .. class)
    if not valid(cls) then error("missing UMG class " .. class) end
    return StaticConstructObject(cls, outer, FName("IcarusDumpBox_" .. class .. "_" .. count))
end

function UI.pad(l, t, r, b) return { Left = l, Top = t, Right = r, Bottom = b } end
local pad = UI.pad

function UI.setColor(textBlock, c) textBlock:SetColorAndOpacity({ SpecifiedColor = c, ColorUseRule = 0 }) end

function UI.label(tree, str, use, size, c)
    local tb = UI.construct("TextBlock", tree)
    Fonts.apply(tb, use, size)
    UI.setColor(tb, c)
    tb:SetText(FText(str))
    return tb
end

-- A box of one colour around some content.
function UI.block(tree, c, padding, content)
    local b = UI.construct("Border", tree)
    b:SetBrushColor(c)
    b:SetPadding(padding)
    if content then b:AddChild(content) end
    return b
end

-- Adds a widget to a horizontal box, centred on the line. fill: take the free space.
function UI.addTo(line, child, padding, fill)
    local slot = line:AddChildToHorizontalBox(child)
    slot:SetVerticalAlignment(UI.CENTER)
    if padding then slot:SetPadding(padding) end
    if fill then slot:SetSize(UI.FILL) end
end

function UI.pathOf(object) return object:GetFullName():match("^%S+%s+(.+)$") end

-- The object with this path if the game still has it, or nil.
-- Looking up an object that is gone is slow, so the log says when that happened.
function UI.find(path)
    if not path then return nil end
    local start = os.clock()
    local object = StaticFindObject(path)
    if valid(object) then return object end
    local ms = (os.clock() - start) * 1000
    if ms >= SLOW_MS and slowNotes < MAX_SLOW_NOTES then
        slowNotes = slowNotes + 1
        UI.log(string.format("slow: %.0f ms to find out that this is gone: %s", ms, path:match("[^/]*$")))
    end
    return nil
end

local STYLE_IMAGES = {
    "UncheckedImage", "UncheckedHoveredImage", "UncheckedPressedImage",
    "CheckedImage", "CheckedHoveredImage", "CheckedPressedImage",
}

-- A checkbox without the engine's pictures. It is used for everything that can be clicked,
-- because a checkbox keeps a click until it is read.
local function clickable(tree, content)
    local cb = UI.construct("CheckBox", tree)
    cb.IsFocusable = false                                                      -- leaves the keyboard alone
    local ok, err = pcall(function()
        cb.WidgetStyle.CheckBoxType = 1                                         -- toggle button
        for _, name in ipairs(STYLE_IMAGES) do cb.WidgetStyle[name].DrawAs = 0 end
    end)
    if not ok then UI.log("could not restyle a button: " .. tostring(err)) end
    cb:AddChild(content)
    return cb
end

-- A flat button. s: size factor. picture: a widget to show before the text, or nil.
-- Returns the widget and its paths, since the game can free it.
function UI.button(tree, str, size, s, picture)
    local text = UI.label(tree, str, "body", size, UI.CREAM)
    text:SetJustification(1)                                                    -- centred
    local content, space = text, pad(10 * s, 6 * s, 10 * s, 6 * s)
    if picture then
        content, space = UI.construct("HorizontalBox", tree), pad(5 * s, 3 * s, 9 * s, 3 * s)
        UI.addTo(content, picture, pad(0, 0, 6 * s, 0))
        UI.addTo(content, text)
    end
    local row = UI.block(tree, UI.ROW, space, content)
    local cb = clickable(tree, row)
    return cb, { cb = UI.pathOf(cb), row = UI.pathOf(row), text = UI.pathOf(text) }
end

-- A small square with a text behind it. The square is amber while the option is on.
function UI.option(tree, str, size, s)
    local square = UI.construct("SizeBox", tree)
    square:SetWidthOverride(size)
    square:SetHeightOverride(size)
    local mark = UI.block(tree, UI.HOVER, pad(0, 0, 0, 0))
    square:AddChild(mark)
    local text = UI.label(tree, str, "body", size, UI.CREAM)
    local line = UI.construct("HorizontalBox", tree)
    UI.addTo(line, square, pad(0, 0, 7 * s, 0))
    UI.addTo(line, text)
    -- The back catches clicks between the letters too.
    local cb = clickable(tree, UI.block(tree, UI.CLEAR, pad(0, 4 * s, 0, 4 * s), line))
    return cb, { cb = UI.pathOf(cb), mark = UI.pathOf(mark), text = UI.pathOf(text) }
end

-- One line of text the player can click into and edit, like the game's own text fields.
-- It gets its full line height, so the letters stay in place while typing.
function UI.field(tree, hint, size)
    local field = UI.construct("EditableText", tree)
    local ok, err = pcall(function()
        local style = field.WidgetStyle
        local sample = UI.label(tree, "", "body", size, UI.CREAM)
        style.Font.FontObject = sample.Font.FontObject
        style.Font.TypefaceFontName = sample.Font.TypefaceFontName
        style.Font.Size = size
        style.ColorAndOpacity.ColorUseRule = 0
        local c = style.ColorAndOpacity.SpecifiedColor
        c.R, c.G, c.B, c.A = UI.CREAM.R, UI.CREAM.G, UI.CREAM.B, UI.CREAM.A
        field.RevertTextOnEscape = false    -- Esc closes the box and keeps what was typed
    end)
    if not ok then UI.log("text field not fully styled: " .. tostring(err)) end
    field:SetHintText(FText(hint))
    return field
end

-- Returns true once for each click. Call every frame.
function UI.clicked(button)
    local cb = UI.find(button.cb)
    if not cb or not cb:IsChecked() then return false end
    cb:SetIsChecked(false)
    return true
end

-- selected: shown in amber.
function UI.paint(button, selected)
    local cb, row, text = UI.find(button.cb), UI.find(button.row), UI.find(button.text)
    if not (cb and row and text) then return end
    local look = selected and "selected" or cb:IsHovered() and "hovered" or "normal"
    if button.look == look then return end
    button.look = look
    row:SetBrushColor(selected and UI.AMBER or look == "hovered" and UI.HOVER or UI.ROW)
    UI.setColor(text, selected and UI.INK or UI.CREAM)
end

function UI.paintOption(option, on)
    if option.on == on then return end
    local mark, text = UI.find(option.mark), UI.find(option.text)
    if not (mark and text) then return end
    option.on = on
    mark:SetBrushColor(on and UI.AMBER or UI.HOVER)
    UI.setColor(text, on and UI.CREAM or UI.MUTED)
end

return UI
