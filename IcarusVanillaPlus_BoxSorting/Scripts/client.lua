-- The player's half: asks the server about the boxes this player looks at or opens, sends the
-- changes, and remembers the answers. Boxes are kept by path, never by reference.

local Protocol = require("protocol")
local UI = require("ui")
local Contents = require("contents")

local Client = { log = function(_) end }

local RETRY_SECONDS = 1.5
local MAX_TRIES = 4
local NO_ANSWER_SECONDS = 3     -- after this long, the server probably doesn't have the mod

local boxes = {}                -- by path: { saved = the last answer, askedAt, changes = { [what] = change } }
local asked = {}                -- request id -> path
local lastId = 0                -- never starts over, so an answer from an old world is ignored
local firstAsk, answered = nil, false
local sorted = false            -- see Client.tookSort

function Client.forget() boxes, asked, firstAsk, answered = {}, {}, nil, false end

local function entry(path)
    if not boxes[path] then boxes[path] = { changes = {} } end
    return boxes[path]
end

local function send(pc, path, verb, value)
    local actor = UI.find(path)
    if not actor then return end
    lastId = lastId + 1
    asked[lastId] = path
    pc.BP_NetworkProxyComponent:Proxy_UpdateSignText(FText(Protocol.packRequest(lastId, verb, value)),
        { R = 1, G = 1, B = 1, A = 1 }, actor, { RowName = FName("None"), DataTableName = FName("None") })
end

-- The change is filled in before the call, because in single player the answer comes during it.
local function sendChange(pc, path, change, now)
    change.at, change.tries, change.id = now, change.tries + 1, lastId + 1
    send(pc, path, change.verb, change.value)
end

-- Keeps a box that is in use up to date, asking again every so many seconds for what others
-- changed. Call every frame while it is in use. verb: "look" or "get", see protocol.lua.
function Client.watch(pc, path, now, verb, seconds)
    local box = entry(path)
    firstAsk = firstAsk or now
    local late = {}
    for what, change in pairs(box.changes) do
        if now - change.at >= RETRY_SECONDS then late[what] = change end
    end
    for what, change in pairs(late) do
        if change.tries < MAX_TRIES then
            sendChange(pc, path, change, now)
        else
            box.changes[what] = nil
            Client.log("the server didn't take a change")
        end
    end
    if next(box.changes) then return end
    if not box.askedAt or now - box.askedAt >= seconds or box.asked == "look" and verb == "get" then
        box.askedAt, box.asked = now, verb
        send(pc, path, verb)
    end
end

-- Returns { label, type, auto, rest, items, result } for a box, with the player's own newest
-- changes already in it. nil before the server's first answer about it.
function Client.get(path)
    local saved = boxes[path] and boxes[path].saved
    if not saved then return nil end
    local box = {}
    for k, v in pairs(saved) do box[k] = v end
    for _, change in pairs(boxes[path].changes) do
        local verb, value = change.verb, change.value
        if verb == "label" or verb == "type" then
            box[verb] = value
        elseif verb == "auto" or verb == "rest" then
            box[verb] = value == "on"
        elseif verb == "drop" then
            local items = {}
            for _, item in ipairs(box.items) do if item ~= value then items[#items + 1] = item end end
            box.items = items
        end
    end
    return box
end

-- True when the server has not answered at all for a while.
function Client.noServer(now) return not answered and firstAsk ~= nil and now - firstAsk > NO_ANSWER_SECONDS end

-- Whether a change makes the server sort: only then its answer is about this sort, because the
-- server repeats the result of the last one.
local function willSort(path, verb)
    if verb ~= "sort" and verb ~= "close" then return false end
    local box = Client.get(path)
    if not box or box.type ~= "input" or verb == "close" and not box.auto then return false end
    local ok, full = pcall(function() return #Contents.stacks(Contents.of(UI.find(path))) > 0 end)
    return ok and full
end

-- True once after a sort that this player started has moved something.
function Client.tookSort()
    local was = sorted
    sorted = false
    return was
end

-- See protocol.lua for the verbs.
function Client.change(pc, path, verb, value, now)
    local change = { verb = verb, value = value or "", tries = 0, sorts = willSort(path, verb) }
    entry(path).changes[verb == "drop" and verb .. " " .. value or verb] = change
    sendChange(pc, path, change, now)
end

local function onMessage(_, message, kind)
    local ok, err = pcall(function()
        if kind:get():ToString() ~= Protocol.NAME then return end
        local id, saved = Protocol.unpackAnswer(message:get():ToString())
        local path = id and asked[id]
        if not path then return end
        asked[id] = nil
        if not answered then answered = true; Client.log("the server has the mod") end
        local box = entry(path)
        box.saved = saved
        -- A change that was sent later than what this answers is still on its way.
        for what, change in pairs(box.changes) do
            if change.id <= id then
                box.changes[what] = nil
                if change.sorts and (tonumber(saved.result:match("^%d+")) or 0) > 0 then sorted = true end
            end
        end
    end)
    if not ok then Client.log("error in an answer: " .. tostring(err)) end
end

function Client.start() RegisterHook("/Script/Engine.PlayerController:ClientMessage", onMessage) end

return Client
