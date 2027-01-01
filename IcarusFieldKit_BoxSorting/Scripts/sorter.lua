-- Moves the items of an input box to the sorted boxes that take them. Runs on the server only.
-- The game's own request for moving a stack does the moving (OnServer_ShiftItemAuto), so its
-- rules for full boxes and stack sizes apply. What has no place stays where it is.

local Contents = require("contents")

local Sorter = { log = function(_) end }

local function countOf(inventory, item) return Contents.totals(Contents.stacks(inventory))[item] or 0 end

-- The boxes that take an item: those that list it, then those that take the rest.
-- boxes: nearest first, each { inventory, takes = { [item] = true }, rest }.
local function homes(boxes, item)
    local list = {}
    for _, b in ipairs(boxes) do if b.takes[item] then list[#list + 1] = b end end
    for _, b in ipairs(boxes) do if b.rest and not b.takes[item] then list[#list + 1] = b end end
    return list
end

-- Why the stacks that are still in the input box are there, for the log.
local function reasons(left, boxes)
    local lines = {}
    for i, stack in ipairs(left) do
        local free = {}
        for j, home in ipairs(homes(boxes, stack.item)) do
            free[j] = Contents.slots(home.inventory) - #Contents.stacks(home.inventory)
        end
        lines[i] = string.format("%s x%d (%s)", stack.item, stack.count,
            #free == 0 and "on no list" or "empty slots in its boxes: " .. table.concat(free, ", "))
    end
    return table.concat(lines, "; ")
end

-- Returns how many stacks moved (whole or in part) and how many stayed.
function Sorter.sort(controller, source, boxes)
    local moved = 0
    for _, stack in ipairs(Contents.stacks(source)) do
        local left, any = stack.count, false
        for _, home in ipairs(homes(boxes, stack.item)) do
            local before, had = countOf(source, stack.item), countOf(home.inventory, stack.item)
            controller:OnServer_ShiftItemAuto(source, stack.slot, home.inventory)
            local gone, came = before - countOf(source, stack.item), countOf(home.inventory, stack.item) - had
            if gone ~= came then
                error(string.format("%d %s left the input box but %d arrived, so sorting stopped", gone, stack.item, came))
            end
            if gone > 0 then any, left = true, left - gone end
            if left <= 0 then break end
        end
        if any then moved = moved + 1 end
    end
    local left = Contents.stacks(source)
    if #left > 0 then Sorter.log("stayed: " .. reasons(left, boxes)) end
    return moved, #left
end

return Sorter
