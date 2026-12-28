-- Remembers what is set for each box, in IcarusDumpBox_boxes_<prospect>.txt in ue4ss\Mods on
-- the server (keep.lua). No game calls here.
--
-- A box is known by its kind and its place. box: { class, x, y, z }, in the game's centimetres.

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

-- Lines from before sorting existed end after the label.
local function parse(line)
    local fields = {}
    for field in (line .. "\t"):gmatch("([^\t]*)\t") do fields[#fields + 1] = field end
    local class, x, y, z = fields[1], tonumber(fields[2]), tonumber(fields[3]), tonumber(fields[4])
    if not (x and y and z and TYPES[fields[5]] and (#fields == 6 or #fields == 8)) then return nil end
    local b = { class = class, x = x, y = y, z = z, type = fields[5], label = fields[6], auto = true, rest = false }
    if fields[7] then b.auto, b.rest = Protocol.unpackFlags(fields[7]) end
    -- "?": the box has never been a sorted box, so it has no list.
    if fields[8] and fields[8] ~= "?" then b.items = Protocol.unpackItems(fields[8]) end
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
        file:write(string.format("%s\t%.1f\t%.1f\t%.1f\t%s\t%s\t%s\t%s\n", b.class, b.x, b.y, b.z,
            b.type, b.label, Protocol.packFlags(b), b.items and Protocol.packItems(b.items) or "?"))
    end
    file:close()
    os.remove(name)
    local ok, renameError = os.rename(name .. ".new", name)
    if not ok then error("cannot replace the box file: " .. tostring(renameError)) end
end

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

-- Returns a copy of what is set for a box: { label, type, auto, rest, items }.
-- label: "" when no player wrote one. items: nil when the box never was a sorted box.
function Store.get(prospect, box)
    local b = find(prospect, box) or { label = "", type = "normal", auto = true, rest = false }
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
        local at = b or box
        list[#list + 1] = { class = box.class, x = at.x, y = at.y, z = at.z, type = settings.type, label = label,
            auto = settings.auto, rest = settings.rest, items = settings.items }
    end
    save(fileName(prospect), list)
    lists[prospect] = list
end

return Store
