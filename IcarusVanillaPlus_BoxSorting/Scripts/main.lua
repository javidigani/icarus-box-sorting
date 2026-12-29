-- IcarusVanillaPlus_BoxSorting
-- Gives every storage box a label and a type (normal container, input box or sorted box), set
-- inside the box's own window. An input box sorts its items into the sorted boxes around it.
-- The label and type also show in the game's own panel when a player points at the box.
-- The server keeps all of it, does the sorting and shares it with every player who has the
-- mod, so the same mod folder goes on the players' PCs and on the server.

local Renamed = require("renamed")
if Renamed.oldCopyIsOn(debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*)[/\\][Ss]cripts[/\\]") or ".") then
    print("[IcarusVanillaPlus_BoxSorting] " .. Renamed.MESSAGE .. "\n")
    return
end

local Tracker = require("tracker")
local UI = require("ui")
local Store = require("store")
local Panel = require("panel")
local Items = require("items")
local LookAt = require("lookat")
local Sounds = require("sounds")
local Box = require("box")
local Contents = require("contents")
local Client = require("client")
local Bar = require("bar")
local Server = require("server")
local Sorter = require("sorter")
local Fonts = require("fonts")

local START_MS = 1000
local OPEN_REFRESH, LOOK_REFRESH = 1, 2     -- seconds between asking the server again
local CLOSED_SECONDS = 0.2      -- a window that is gone this long is closed
local TYPING_PAUSE = 0.7        -- a label is saved when the player stops typing for this long

local function log(msg) print("[IcarusVanillaPlus_BoxSorting] " .. msg .. "\n") end
for _, part in ipairs({ Tracker, UI, Store, Panel, Items, Sounds, LookAt, Contents, Client, Server, Sorter, Fonts }) do part.log = log end

local source = debug.getinfo(1, "S").source:gsub("^@", "")
local Keep = require("keep")
Keep.log = log
Store.folder = source:match("^(.*)[/\\][Ss]cripts[/\\]") or "."

local valid = UI.valid

-- The engine object lives as long as the game, so it is safe to keep. Everything else is
-- looked up again on each use, because the game frees objects on its own.
-- A dedicated server has no local player, so there only the server half does anything.
local engine = nil
local function localController()
    if not valid(engine) then engine = FindFirstOf("GameEngine") end
    if not valid(engine) then return nil end
    local ok, pc = pcall(function() return engine.GameViewport.GameInstance.LocalPlayers[1].PlayerController end)
    return ok and valid(pc) and pc or nil
end

local world = nil
local pointed = nil             -- the box the player points at: { address, path }, no path for other things
local opened = nil              -- the box whose window is open: { path, goneAt }
local typed = nil               -- the label being typed: { path, text, changedAt, kept = the text that needs no saving }

local function saveLabel(pc, now)
    if typed.text == typed.kept then return end
    local box, label = Client.get(typed.path), Store.clean(typed.text)
    if not box then return end
    typed.kept = typed.text
    if box.label ~= label then Client.change(pc, typed.path, "label", label, now) end
end

-- Saves a label by itself: after a short pause in typing, and at once when the player leaves the
-- text field or closes the box in any way.
local function updateTyping(pc, open, now)
    local path = open and UI.pathOf(open.actor)
    local text = open and Panel.typing(open)
    if typed and (not text or typed.path ~= path) then
        saveLabel(pc, now)
        -- The same window can go on to another box. What is in the field belongs to the old one.
        typed = text and { path = path, text = text, changedAt = now, kept = text } or nil
    elseif text and not typed then
        local box = Client.get(path)
        typed = { path = path, text = text, changedAt = now, kept = box and box.label or text }
    elseif text and text ~= typed.text then
        typed.text, typed.changedAt = text, now
    elseif text and now - typed.changedAt >= TYPING_PAUSE then
        saveLabel(pc, now)
    end
end

local function updateWindow(pc, open, now)
    local path = UI.pathOf(open.actor)
    Client.watch(pc, path, now, "get", OPEN_REFRESH)
    local keepLabel = typed ~= nil and typed.path == path
    local box = Client.get(path)
    for _, click in ipairs(Panel.update(open, box, Client.noServer(now), keepLabel)) do
        local verb, value = click[1], click[2]
        Sounds.play(pc, verb == "drop" and Sounds.REMOVE or Sounds.CLICK)
        if verb ~= "type" or value ~= box.type then Client.change(pc, path, verb, value, now) end
    end
end

-- Tells the server when the player is done with a box, because that is when it sorts.
local function updateClosing(pc, open, now)
    local path = open and UI.pathOf(open.actor)
    if opened and path ~= opened.path then
        opened.goneAt = opened.goneAt or now
        if not path and now - opened.goneAt < CLOSED_SECONDS then return end
        local box = Client.get(opened.path)
        if box and box.type ~= "normal" then Client.change(pc, opened.path, "close", nil, now) end
        opened = nil
    end
    if path then opened = { path = path } end
end

local function updateLook(pc, now)
    local pawn = pc.Pawn
    -- Menus, inventory and other windows show the mouse cursor.
    if not valid(pawn) or pc.bShowMouseCursor then return LookAt.hide() end
    local target = LookAt.target(pawn)
    local address = target and target:GetAddress()
    if not target then
        pointed = nil
    elseif not pointed or pointed.address ~= address then
        pointed = { address = address, path = Box.is(target) and UI.pathOf(target) or nil }
    end
    local path = pointed and pointed.path
    if not path then return LookAt.hide() end
    Client.watch(pc, path, now, "look", LOOK_REFRESH)
    local box = Client.get(path)
    if not box or (box.label == "" and box.type == "normal") then return LookAt.hide() end
    LookAt.show(path, box)
end

local SLOW_SECONDS, MAX_SLOW_NOTES = 0.008, 500
local slowNotes = 0
local lastError = {}
local function try(what, fn, ...)
    local start = os.clock()
    local ok, result = pcall(fn, ...)
    local took = os.clock() - start
    if took >= SLOW_SECONDS and slowNotes < MAX_SLOW_NOTES then
        slowNotes = slowNotes + 1
        log(string.format("slow: %s took %.0f ms", what, took * 1000))
    end
    if ok then return result end
    local err = tostring(result)
    if lastError[what] ~= err then lastError[what] = err; log(what .. ": " .. err) end
end

local function tick()
    local pc = localController()
    if not pc then return end
    local w, now = pc:GetWorld(), os.clock()
    local address = valid(w) and w:GetAddress() or nil
    if address ~= world then
        world, pointed, opened, typed = address, nil, nil, nil
        Client.forget()
        -- The searches for what already exists take a moment, so they are done while the map loads.
        if address then Panel.onWorld(); LookAt.onWorld(); Fonts.onWorld() end
        if address and pc:HasAuthority() then Server.onWorld(address) end
    end
    if not address then return end

    local open = try("container window", Panel.open)
    try("label", updateTyping, pc, open, now)
    if open then try("box settings", updateWindow, pc, open, now) end
    try("closing", updateClosing, pc, open, now)
    try("pointing", updateLook, pc, now)
    if Client.tookSort() then Bar.did() end
end

Client.start()
LoopInGameThreadWithDelay(START_MS, function() Server.start(); LookAt.start() end)
local function safeTick() try("tick", tick) end
if EngineTickAvailable then
    LoopInGameThreadAfterFrames(1, safeTick)
else
    LoopInGameThreadWithDelay(16, safeTick)
end

Bar.tell("", false)
log("loaded")
