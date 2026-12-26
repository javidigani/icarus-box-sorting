-- The game's own name and picture of an item, from its data tables. Read only.
-- An item's row in the table of all items points to a row in the table of things that fit in
-- an inventory, and that one has the name and the icon.

local UI = require("ui")

local Items = { log = function(_) end }

local TABLES = { static = "ItemsStaticTable", itemable = "ItemableTable" }

local paths = nil               -- the tables' paths, found the first time they are needed
local reported = {}

local function report(text)
    if not reported[text] then reported[text] = true; Items.log(text) end
end

local function rowOf(which, name)
    if not paths then
        paths = {}
        for key, class in pairs(TABLES) do
            for _, t in ipairs(FindAllOf(class) or {}) do
                if UI.valid(t) and #t > 0 and not paths[key] then paths[key] = UI.pathOf(t) end
            end
            report("item table: " .. (paths[key] or "no " .. class))
        end
    end
    local t = UI.find(paths[which])
    return t and t:FindRow(name) or nil
end

local function itemable(item)
    local ok, row = pcall(function()
        local static = rowOf("static", item)
        return static and rowOf("itemable", static.Itemable.RowName:ToString())
    end)
    if not ok then report("cannot read an item's data: " .. tostring(row)) end
    return ok and row or nil
end

-- "Item_Cooked_Meat" -> "Cooked Meat", for when the game's name can't be read.
local function madeUpName(item)
    return (item:gsub("^Itemable_", ""):gsub("^Item_", ""):gsub("_", " "):gsub("(%l)(%u)", "%1 %2"))
end

function Items.name(item)
    local row = itemable(item)
    local ok, name = pcall(function() return row.DisplayName:ToString() end)
    return ok and name ~= "" and name or madeUpName(item)
end

-- Puts an item's icon in an Image widget. The game loads the picture when it isn't loaded yet.
-- Returns false when there is none.
function Items.showIcon(image, item)
    local row = itemable(item)
    if not row then return false end
    local ok, err = pcall(function() image:SetBrushFromSoftTexture(row.Icon, false) end)
    if not ok then report("cannot show an item's icon: " .. tostring(err)) end
    return ok
end

return Items
