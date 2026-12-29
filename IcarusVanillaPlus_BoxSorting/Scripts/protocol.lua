-- How a player's game and the server talk to each other. No new network messages can be added
-- to the game from Lua, so two of its own are used:
-- * Player to server: the request behind the game's sign window (Proxy_UpdateSignText), aimed at
--   the box. A box is no sign, so the game itself does nothing with it.
-- * Server to player: the engine's ClientMessage, with this mod's name as the message type.
--
-- Requests, with their value:
--   look            asks for what is saved, for a player who points at the box
--   get             the same with the box open: the server also checks what was put in
--   label (text)    type (normal, input or sorted)
--   auto (on, off)  input box: sort when the box is closed
--   rest (on, off)  sorted box: catch-all for leftover items
--   drop (item)     sorted box: take an item off the list
--   close           the player closed the box
--   sort            sort now

-- NAME is the mod's earlier folder name. It stays, so that a player and a server can have versions
-- from before and after the folder was renamed.
local Protocol = { NAME = "IcarusDumpBox" }

-- id: comes back in the answer.
function Protocol.packRequest(id, verb, value) return Protocol.NAME .. " " .. id .. " " .. verb .. "\n" .. (value or "") end

function Protocol.unpackRequest(message)
    local name, id, verb, value = message:match("^(%S+) (%d+) (%a+)\r?\n([^\r\n]*)$")
    if name ~= Protocol.NAME then return nil end
    return { id = tonumber(id), verb = verb, value = value }
end

function Protocol.packFlags(box) return "-" .. (box.auto and "a" or "") .. (box.rest and "r" or "") end
function Protocol.unpackFlags(flags) return flags:find("a", 1, true) ~= nil, flags:find("r", 1, true) ~= nil end
function Protocol.packItems(items) return table.concat(items or {}, "|") end
function Protocol.unpackItems(text)
    local items = {}
    for item in text:gmatch("[^|]+") do items[#items + 1] = item end
    return items
end

-- Every answer holds all that is saved for the box. result: about the last sort, "-" for
-- nothing, "waiting" when only the type changed so far, "stopped" when something went wrong, or
-- "<stacks moved>,<stacks that stayed>".
function Protocol.packAnswer(id, box, result)
    return string.format("%d %s %s %s\n%s\n%s", id, box.type, Protocol.packFlags(box), result,
        box.label, Protocol.packItems(box.items))
end

function Protocol.unpackAnswer(message)
    local id, type, flags, result, label, items =
        message:match("^(%d+) (%a+) (%S+) (%S+)\r?\n([^\r\n]*)\r?\n([^\r\n]*)$")
    if not id then return nil end
    local box = { type = type, label = label, result = result, items = Protocol.unpackItems(items) }
    box.auto, box.rest = Protocol.unpackFlags(flags)
    return tonumber(id), box
end

return Protocol
