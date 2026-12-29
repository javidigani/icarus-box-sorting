-- The server's half: keeps what is set for each box (store.lua), answers the players and sorts.
-- It also runs in the game of a player who plays alone or hosts.

local Protocol = require("protocol")
local Store = require("store")
local Box = require("box")
local Contents = require("contents")
local Sorter = require("sorter")
local Tracker = require("tracker")
local UI = require("ui")

local Server = { log = function(_) end }

local REQUEST = "/Game/BP/Player/BP_NetworkProxyComponentSurvival.BP_NetworkProxyComponentSurvival_C:Proxy_UpdateSignText"
local RANGE = 3000              -- how far a sorted box may be from the input box, in centimetres

local FRESH_SECONDS = 3         -- older counts say nothing about what a player just did
local SPOILED = "^Spoiled"      -- the game's names for what food and plants turn into

local valid = UI.valid
local hooked = false

Tracker.add("boxes", "/Script/Icarus.Deployable", "Deployable", function(_, object) return Box.is(object) end)

-- What is known only while the server runs, by the box's path. Starts over with each world.
local world = nil
-- counts: by player, { at, box, own }: how many of each item the box held and the player carried
-- when that player's game last asked about the box.
local known = {}                -- { counts, waiting, result }
local idsAdded = false

-- Call when a map loads. A dedicated server has nobody to tell it, so there it runs with the
-- first request instead.
function Server.onWorld(address)
    if address == world then return end
    world, known, idsAdded = address, {}, false
    Tracker.seed("boxes")
end

-- The id of the prospect being played, which the boxes are kept under.
local function prospectOf(controller)
    local id = controller:GetWorld().GameState.ReplicatedActiveProspect.ProspectID:ToString()
    if id == "" then error("this prospect has no id yet") end
    return id
end

local function itemsIn(actor)
    local inventory = Contents.of(actor)
    return inventory and Contents.totals(Contents.stacks(inventory)) or {}
end

local function sameItems(a, b)
    for item, n in pairs(a) do if b[item] ~= n then return false end end
    for item in pairs(b) do if not a[item] then return false end end
    return true
end

-- Adds items to a box's list: { [item] = anything }. Returns true if any was new.
local function learn(box, items)
    local listed, new = {}, {}
    for _, item in ipairs(box.items or {}) do listed[item] = true end
    for item in pairs(items) do if not listed[item] then new[#new + 1] = item end end
    if #new == 0 and box.items then return false end
    table.sort(new)
    box.items = box.items or {}
    for _, item in ipairs(new) do box.items[#box.items + 1] = item end
    return true
end

-- What a box that becomes a sorted box starts its list with. Nobody can tell whether spoiled
-- things in it were put in or went bad there, so those are left out.
local function startingItems(items)
    local list = {}
    for item in pairs(items) do if not item:find(SPOILED) then list[item] = true end end
    return list
end

local loggedPlayer = false

-- The items this player put in the box since their game last asked about it: the box has more
-- of them and the player carries fewer. Food that spoils in the box adds an item too, but no
-- player loses one, so that doesn't count.
local function putIn(controller, state, items)
    local pawn = controller.Pawn
    if not valid(pawn) then return {} end
    local player, now, added = UI.pathOf(controller), os.clock(), {}
    local own, inventories = Contents.carriedBy(pawn)
    if not loggedPlayer then loggedPlayer = true; Server.log("first player read: " .. inventories .. " inventories") end
    local before = state.counts[player]
    if before and now - before.at <= FRESH_SECONDS then
        for item, n in pairs(items) do
            if n > (before.box[item] or 0) and (own[item] or 0) < (before.own[item] or 0) then added[item] = true end
        end
    end
    state.counts[player] = { at = now, box = items, own = own }
    return added
end

local function save(prospect, id, box)
    Store.set(prospect, id, box)
    Server.log(string.format("saved: %s, %s, %d items listed", box.type,
        box.label ~= "" and "labeled" or "unlabeled", #(box.items or {})))
end

-- The sorted boxes around an input box, nearest first, as sorter.lua wants them.
local function sortedAround(prospect, source)
    local from, sourcePath, list = source:K2_GetActorLocation(), UI.pathOf(source), {}
    Tracker.each("boxes", function(actor)
        local at = actor:K2_GetActorLocation()
        local d = (at.X - from.X) ^ 2 + (at.Y - from.Y) ^ 2 + (at.Z - from.Z) ^ 2
        local path = UI.pathOf(actor)
        if d > RANGE * RANGE or path == sourcePath then return end
        local id = Box.identity(actor)
        local box = Store.get(prospect, id)
        local inventory = box.type == "sorted" and Contents.of(actor)
        if not inventory then return end
        if not box.items and learn(box, startingItems(itemsIn(actor))) then save(prospect, id, box) end
        local takes = {}
        for _, item in ipairs(box.items) do takes[item] = true end
        list[#list + 1] = { actor = actor, path = path, inventory = inventory, d = d, takes = takes, rest = box.rest }
    end)
    table.sort(list, function(a, b) return a.d < b.d end)
    return list
end

local function sort(controller, prospect, source, state)
    local inventory = Contents.of(source)
    if not inventory then error("cannot read what is in the input box") end
    local around = sortedAround(prospect, source)
    local moved, stayed = Sorter.sort(controller, inventory, around)
    state.result = moved .. "," .. stayed
    -- What sorting brought in is not something a player put in there.
    for _, home in ipairs(around) do
        if known[home.path] then known[home.path].counts = {} end
    end
    Server.log(string.format("sorted: %d stacks moved, %d stayed, %d sorted boxes in range", moved, stayed, #around))
end

-- Changes one setting. Returns true if it is different now.
local function apply(box, verb, value)
    local new = value
    if verb == "label" then
        new = Store.clean(value)
    elseif verb == "type" then
        if not Store.isType(value) then return false end
    elseif verb == "auto" or verb == "rest" then
        new = value == "on"
    elseif verb == "drop" then
        for i, item in ipairs(box.items or {}) do
            if item == value then table.remove(box.items, i); return true end
        end
        return false
    else
        return false
    end
    if box[verb] == new then return false end
    box[verb] = new
    return true
end

-- Once per world, with the first request: by then the game has loaded all boxes.
local function addIds(prospect)
    if idsAdded then return end
    idsAdded = true
    local boxes = {}
    Tracker.each("boxes", function(actor) boxes[#boxes + 1] = Box.identity(actor) end)
    Store.addIds(prospect, boxes)
end

local function answer(controller, actor, request)
    Server.onWorld(controller:GetWorld():GetAddress())
    local prospect, id, path = prospectOf(controller), Box.identity(actor), UI.pathOf(actor)
    addIds(prospect)
    if not known[path] and Store.isReplaced(prospect, id) then
        Server.log("a new box stands where another one was, so it starts with nothing set")
    end
    local box, state = Store.get(prospect, id), known[path] or { counts = {} }
    known[path] = state

    local changed = apply(box, request.verb, request.value)
    -- Reading what a box and a player hold takes a few milliseconds, so only when it is needed.
    local looking = request.verb == "look"
    local items = not looking and itemsIn(actor) or {}
    local added = not looking and box.type == "sorted" and putIn(controller, state, items) or {}
    if request.verb == "drop" then added[request.value] = nil end
    if changed and request.verb == "type" then
        -- Changing the type alone never moves anything, also not when the box is closed next.
        state.waiting = box.type == "input" and next(items) and items or nil
        state.result = nil
        if box.type == "sorted" then learn(box, startingItems(items)) end
    elseif not looking and box.type == "sorted" and learn(box, box.items and added or startingItems(items)) then
        changed = true
    end
    if changed then save(prospect, id, box) end

    if box.type == "input" and next(items) then
        local onlyTypeChanged = state.waiting and sameItems(state.waiting, items)
        if request.verb == "sort" or request.verb == "close" and box.auto and not onlyTypeChanged then
            local ok, err = pcall(sort, controller, prospect, actor, state)
            if not ok then
                state.result = "stopped"
                Server.log("error while sorting: " .. tostring(err))
            end
            state.waiting = nil
        elseif request.verb == "close" then
            state.waiting = nil
        end
    end
    local result = state.waiting and "waiting" or state.result or "-"
    controller:ClientMessage(Protocol.packAnswer(request.id, box, result), FName(Protocol.NAME), 0)
end

local lastError = nil
local function onRequest(context, text, _, target)
    local ok, err = pcall(function()
        local request = Protocol.unpackRequest(text:get():ToString())
        if not request then return end          -- a real sign
        local controller, actor = context:get():GetOwner(), target:get()
        if not valid(controller) or not controller:HasAuthority() or not valid(actor) then return end
        if Box.is(actor) then answer(controller, actor, request) end
    end)
    err = not ok and tostring(err) or nil
    if err and err ~= lastError then Server.log("error: " .. err) end
    lastError = err
end

-- The game loads the request's class with the first map, so keep trying until it is there.
function Server.start()
    if hooked or not valid(StaticFindObject(REQUEST)) then return end
    RegisterHook(REQUEST, onRequest)
    hooked = true
    Server.log("ready to keep boxes")
end

return Server
