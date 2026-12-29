-- Remembers what is set for each box, in IcarusVanillaPlus_BoxSorting_boxes_<prospect>.txt in ue4ss\Mods on
-- the server (keep.lua). No game calls here.
--
-- box: { class, x, y, z, id }, see Box.identity. Places are in the game's centimetres. A box with
-- another id than the saved one is a new box in an old one's place, so nothing is set for it yet.

local Protocol = require("protocol")
local Keep = require("keep")

local Store = { log = function(_) end, folder = "." }

local SAME_PLACE = 20           -- a box within this distance of the saved place is the same one
local MAX_CHARS = 24
local TYPES = { normal = true, input = true, sorted = true }

local lists = {}                -- the saved boxes by prospect

function Store.isType(type) return TYPES[type] == true end

-- One line of text without spaces around it, at most MAX_CHARS long.
function Store.clean(label)
    label = label:gsub("%c", " "):gsub("%s+", " "):gsub("^ ", "")
    local chars = 0
    for pos in label:gmatch("()[^\128-\191]") do
        chars = chars + 1
        if chars > MAX_CHARS then label = label:sub(1, pos - 1); break end
    end
    return (label:gsub(" $", ""))
end

local function fileName(prospect)
    local name = "boxes_" .. prospect:gsub("[^%w_-]", "_") .. ".txt"
    return Keep.path(Store.folder, name), Store.folder .. "/" .. name
end

-- Lines from before sorting existed end after the label, and older ones have no id.
local function parse(line)
    local fields = {}
    for field in (line .. "\t"):gmatch("([^\t]*)\t") do fields[#fields + 1] = field end
    local class, x, y, z = fields[1], tonumber(fields[2]), tonumber(fields[3]), tonumber(fields[4])
    if not (x and y and z and TYPES[fields[5]] and (#fields == 6 or #fields == 8 or #fields == 9)) then return nil end
    local b = { class = class, x = x, y = y, z = z, type = fields[5], label = fields[6], auto = true, rest = false }
    if fields[7] then b.auto, b.rest = Protocol.unpackFlags(fields[7]) end
    -- "?": the box has never been a sorted box, so it has no list.
    if fields[8] and fields[8] ~= "?" then b.items = Protocol.unpackItems(fields[8]) end
    b.id = math.tointeger(tonumber(fields[9]))
    return b
end

local function load(name, old)
    name = Keep.find(name, old) or name
    local file = io.open(name, "rb")
    if not file then return {} end
    local data = file:read("a")
    file:close()
    local list = {}
    for line in data:gmatch("[^\r\n]+") do
        list[#list + 1] = parse(line) or error("a line in " .. name .. " is damaged, not touching the file: " .. line)
    end
    Store.log(#list .. " saved boxes loaded")
    return list
end

local function save(name, list)
    local file, err = io.open(name .. ".new", "wb")
    if not file then error("cannot save the boxes: " .. tostring(err)) end
    for _, b in ipairs(list) do
        file:write(string.format("%s\t%.1f\t%.1f\t%.1f\t%s\t%s\t%s\t%s\t%s\n", b.class, b.x, b.y, b.z,
            b.type, b.label, Protocol.packFlags(b), b.items and Protocol.packItems(b.items) or "?", b.id or "?"))
    end
    file:close()
    os.remove(name)
    local ok, renameError = os.rename(name .. ".new", name)
    if not ok then error("cannot replace the box file: " .. tostring(renameError)) end
end

-- What is saved for a box's place, and its index in the list.
local function find(prospect, box)
    if not lists[prospect] then lists[prospect] = load(fileName(prospect)) end
    local best, bestIndex, bestD = nil, nil, SAME_PLACE * SAME_PLACE
    for i, b in ipairs(lists[prospect]) do
        local dx, dy, dz = b.x - box.x, b.y - box.y, b.z - box.z
        local d = dx * dx + dy * dy + dz * dz
        if b.class == box.class and d <= bestD then best, bestIndex, bestD = b, i, d end
    end
    return best, bestIndex
end

local function isOther(saved, box) return saved.id ~= nil and box.id ~= nil and saved.id ~= box.id end

-- True when the settings saved for this place belong to a box that is gone.
function Store.isReplaced(prospect, box)
    local b = find(prospect, box)
    return b ~= nil and isOther(b, box)
end

-- Adds the ids to settings from before ids were saved. boxes: the boxes that exist now.
function Store.addIds(prospect, boxes)
    local added = 0
    for _, box in ipairs(boxes) do
        local b = find(prospect, box)
        if b and not b.id and box.id then b.id, added = box.id, added + 1 end
    end
    if added == 0 then return end
    save(fileName(prospect), lists[prospect])
    Store.log("ids added to " .. added .. " saved boxes")
end

-- Returns a copy of what is set for a box: { label, type, auto, rest, items }.
-- label: "" when no player wrote one. items: nil when the box never was a sorted box.
function Store.get(prospect, box)
    local b = find(prospect, box)
    if not b or isOther(b, box) then b = { label = "", type = "normal", auto = true, rest = false } end
    return { label = b.label, type = b.type, auto = b.auto, rest = b.rest,
        items = b.items and table.move(b.items, 1, #b.items, 1, {}) }
end

function Store.set(prospect, box, settings)
    assert(TYPES[settings.type], "unknown box type")
    local label = Store.clean(settings.label)
    local b, index = find(prospect, box)
    local list = {}
    for i, other in ipairs(lists[prospect]) do if i ~= index then list[#list + 1] = other end end
    -- A normal box without a label is the default, so there is nothing to remember.
    if label ~= "" or settings.type ~= "normal" then
        local at = b and not isOther(b, box) and b or box
        list[#list + 1] = { class = box.class, x = at.x, y = at.y, z = at.z, type = settings.type, label = label,
            auto = settings.auto, rest = settings.rest, items = settings.items, id = box.id or at.id }
    end
    save(fileName(prospect), list)
    lists[prospect] = list
end

return Store
