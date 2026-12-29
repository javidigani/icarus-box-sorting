-- Runs the whole mod against a small stand-in for the game. It can't prove anything about the
-- real game. Run from the repository's folder: lua5.4 tests/box_test.lua
local SCRIPTS = "IcarusVanillaPlus_BoxSorting/Scripts/"
package.path = SCRIPTS .. "?.lua;" .. package.path

local objects, nextId, logs, notify, hooks = {}, 0, {}, {}, {}
function print(s) logs[#logs + 1] = s end
local function str(s) return { ToString = function() return s end } end
function FText(s) return str(s) end
function FName(s) return str(s) end
function NotifyOnNewObject(_, f) notify[#notify + 1] = f end
function StaticFindObject(p) return objects[p] end
function FindAllOf(name)
    local list = {}
    for _, o in pairs(objects) do if o.cls and o.cls.name == name then list[#list + 1] = o end end
    return list
end
EngineTickAvailable = true
local tick, later
function LoopInGameThreadWithDelay(_, f) later = f end
function RegisterHook(name, f) hooks[name:match("[^:]+$")] = f end
local function param(v) return { get = function() return v end } end
function LoopInGameThreadAfterFrames(_, f) tick = f end
local clock = 0
os.clock = function() return clock end

local classes = {}
local function class(name, super)
    local c = { name = name, super = super }
    function c:IsValid() return true end
    function c:GetFName() return str(name) end
    function c:GetSuperStruct() return super end
    classes[name] = c
    return c
end

-- A game object. Unknown calls fail, as they would in the game.
local W = {}
W.__index = W
local function new(cls, outer, name)
    nextId = nextId + 1
    local o = setmetatable({ cls = cls, outer = outer, path = "/Game/" .. (name or cls.name .. nextId), id = nextId,
        kids = {}, visible = 0 }, W)
    objects[o.path] = o
    return o
end
function W:IsValid() return objects[self.path] == self end
function W:GetClass() return self.cls end
function W:GetOuter() return self.outer end
function W:GetFullName() return self.cls.name .. " " .. self.path end
function W:GetAddress() return self.id end
function W:GetParent() return self.parent end
function W:SetVisibility(v) self.visible = v end
function W:IsVisible() return self.visible ~= 1 and self.visible ~= 2 end
function W:IsInViewport() if not self.user then error("no such function") end return self.inViewport == true end
function W:AddToViewport() self.inViewport = true end
function W:RemoveFromParent() self.inViewport = false end
local function addChild(self, w)
    self.kids[#self.kids + 1] = w; w.parent = self
    return setmetatable({}, { __index = function() return function() end end })
end
W.AddChild, W.AddChildToVerticalBox, W.AddChildToHorizontalBox, W.AddChildToWrapBox = addChild, addChild, addChild, addChild
function W:GetChildrenCount() return #self.kids end
function W:SetText(t) self.text = t:ToString() end
function W:GetText() return str(self.text or "") end
function W:IsChecked() return self.checked == true end
function W:SetIsChecked(v) self.checked = v end
function W:IsHovered() return false end
function W:SetBrushColor(c) self.brush = c end
function W:SetColorAndOpacity(c) self.color = c.SpecifiedColor end
function W:SetHintText(t) self.hint = t:ToString() end
function W:SetBrushFromSoftTexture(t) self.icon = t end
function W:HasKeyboardFocus() return self.focus == true end
function W:ClearChildren() for _, k in ipairs(self.kids) do objects[k.path] = nil end self.kids = {} end
for _, n in ipairs({ "SetPadding", "SetJustification", "SetFont", "SetClipping", "SetInnerSlotPadding",
    "SetWidthOverride", "SetHeightOverride", "SetMaxDesiredHeight" }) do W[n] = function() end end
function W:K2_GetActorLocation() return { X = self.x, Y = self.y, Z = self.z } end

for _, n in ipairs({ "UserWidget", "WidgetTree", "CanvasPanel", "TextBlock", "Border", "CheckBox", "HorizontalBox",
    "VerticalBox", "SizeBox", "EditableText", "WrapBox", "ScrollBox", "Image" }) do objects["/Script/UMG." .. n] = class(n) end
function StaticConstructObject(cls, outer, name)
    local o = new(cls, outer, name:ToString())
    o.user = cls.name == "UserWidget"
    o.Font = { FontObject = {}, TypefaceFontName = str("Regular") }
    local deep = {}
    deep.__index = function(t, k) t[k] = setmetatable({}, deep); return t[k] end
    o.WidgetStyle = setmetatable({}, deep)
    return o
end

-- The game's item tables. Item_Wood is missing, to check the fallback.
local function dataTable(name, rows)
    local t = new(class(name))
    t.FindRow = function(_, row) return rows[row] end
    setmetatable(t, { __index = W, __len = function() return 1 end })
end
dataTable("ItemsStaticTable", { Item_Cooked_Meat = { Itemable = { RowName = str("Itemable_X") } } })
dataTable("ItemableTable", { Itemable_X = { DisplayName = str("Grilled Meat"), Icon = "T_Meat" } })

-- The game's sounds. The second one is only there after it is loaded.
local played = {}
local function sound(name) local p = "/Game/FMOD/Events/UI/Generic/" .. name; new(class("FMODEvent"), nil, (p .. "." .. name):sub(7)).sound = name end
sound("UI_GENERIC_BUTTON_CLICK")
function LoadAsset(p) sound(p:match("[^.]+$")) end
objects["/Script/FMODStudio.Default__FMODBlueprintStatics"] = { PlayEvent2D = function(_, _, event) played[#played + 1] = event.sound end }

-- The world: a player, two crates and a trough-like thing that isn't a box.
local base = class("BP_DeployableContainerBase_C")
local crateClass, otherClass = class("BP_Wood_Crate_C", base), class("BP_Buffalo_C")
local function array(t) return { ForEach = function(_, f) for i, v in ipairs(t) do f(i, param(v)) end end } end
local function slot(item, n)
    return { item = item, n = n, ItemData = { ItemStaticData = { RowName = str(item or "None") },
        ItemDynamicData = array({ { PropertyType = 6, Value = 5 }, { PropertyType = 7, Value = n or 0 } }) } }
end
local function actor(cls, x)
    local a = new(cls); a.x, a.y, a.z = x, 0, 0
    lastUID = (lastUID or 100) + 1; a.IcarusUID = lastUID
    a.inv = new(class("Inventory")); a.inv.list = {}
    for i = 1, 4 do a.inv.list[i] = slot() end
    a.inv.Slots = { Slots = { ForEach = function(_, f) array(a.inv.list):ForEach(f) end } }
    function a:GetComponentByClass() return { IsValid = a.IsValid and function() return true end, OwnedBehaviours = array({ a.inv }) } end
    for _, f in ipairs(notify) do f(a) end
    return a
end
objects["/Script/Icarus.InventoryComponent"] = class("InventoryComponent")
local MAX = 100
local function put(a, item, n)          -- fills stacks first, then empty slots; returns what fits
    local left, list = n, a.inv.list
    for pass = 1, 2 do
        for i, s in ipairs(list) do
            if left > 0 and (pass == 1 and s.item == item or pass == 2 and not s.item) then
                local m = math.min(MAX - (s.n or 0), left)
                if m > 0 then list[i] = slot(item, (s.n or 0) + m); left = left - m end
            end
        end
    end
    return n - left
end
local function holds(a)
    local t = {}
    for _, s in ipairs(a.inv.list) do if s.item then t[#t + 1] = s.item .. s.n end end
    return table.concat(t, " ")
end
local NEW = function() return actor(crateClass, 220), actor(crateClass, 400), actor(crateClass, 5000) end
local crate, buffalo, crate2, near, far = actor(crateClass, 100), actor(otherClass, 0)
local function add(a, list) a.inv.list = list or {}; for i = #a.inv.list + 1, 8 do a.inv.list[i] = slot() end end
local prospect = "Test:1"
local function newWorld()
    local w = new(class("World"))
    w.GameState = { ReplicatedActiveProspect = { ProspectID = { ToString = function() return prospect end } } }
    return w
end
local world = newWorld()
local pawn = actor(class("Pawn"), 0)
add(pawn, { slot("Item_Wood", 80), slot("Item_Stone", 100), slot("Spoiled_Meat", 9) })
-- A player drags some of an item into a box.
local function give(a, index, item, n)
    for i, s in ipairs(pawn.inv.list) do
        if s.item == item then pawn.inv.list[i] = s.n > n and slot(item, s.n - n) or slot() end
    end
    a.inv.list[index] = slot(item, (a.inv.list[index].n or 0) + n)
end
local lookedAt = nil
pawn.CachedActiveInteractableHit = { Actor = { Get = function() return lookedAt end } }
local pc = new(class("PC")); pc.Pawn, pc.bShowMouseCursor = pawn, false
function pc:GetWorld() return world end
-- Single player: the same game is player and server, so a message arrives during the call.
local serverHasMod, requests = true, 0
objects["/Game/BP/Player/BP_NetworkProxyComponentSurvival.BP_NetworkProxyComponentSurvival_C:Proxy_UpdateSignText"] =
    { IsValid = function() return true end }
function pc:HasAuthority() return true end
function pc:OnServer_ShiftItemAuto(from, index, to)
    local s = from.list[index + 1]
    local owner = { inv = to }
    local m = put(owner, s.item, s.n)
    from.list[index + 1] = m < s.n and slot(s.item, s.n - m) or slot()
end
function pc:ClientMessage(text, kind) hooks.ClientMessage(param(pc), param(str(text)), param(kind)) end
pc.BP_NetworkProxyComponent = { GetOwner = function() return pc end }
function pc.BP_NetworkProxyComponent:Proxy_UpdateSignText(text, color, target)
    requests = requests + 1
    if serverHasMod then hooks.Proxy_UpdateSignText(param(self), param(text), param(color), param(target)) end
end
local engine = new(class("GameEngine"))
engine.GameViewport = { GameInstance = { LocalPlayers = { { PlayerController = pc } } } }
function FindFirstOf(n) return n == "GameEngine" and engine or nil end

local chestClass = class("UMG_Chest_C")
local function openChest(target)
    local s = new(chestClass)
    s.user, s.inViewport, s.LinkedActor = true, true, target
    s.WidgetTree = new(classes.WidgetTree, s)
    s.InventoryVertBox = new(classes.VerticalBox, s.WidgetTree)
    local root = new(classes.Border, s.WidgetTree); addChild(root, s.InventoryVertBox)
    addChild(s.InventoryVertBox, new(classes.Border, s.WidgetTree))
    for _, f in ipairs(notify) do f(s) end
    pc.bShowMouseCursor = true
    return s
end
local function closeChest(s)
    for p, o in pairs(objects) do if o == s or o.outer == s.WidgetTree then objects[p] = nil end end
    pc.bShowMouseCursor = false
end
local function step(n) for _ = 1, n or 1 do clock = clock + 0.2; tick() end end

local function walk(w, fn) fn(w); for _, k in ipairs(w.kids or {}) do walk(k, fn) end end
local function texts(w)
    local t = {}
    local function visit(k)
        if k.visible == 1 then return end
        if k.text then t[#t + 1] = k.text end
        for _, kid in ipairs(k.kids) do visit(kid) end
    end
    visit(w)
    return table.concat(t, "|")
end
local function button(w, text)
    local found
    walk(w, function(k) if k.cls.name == "CheckBox" and texts(k) == text then found = k end end)
    return assert(found, "no button " .. text)
end
local function selected(w, text) return button(w, text).kids[1].brush.R > 0.9 end
local function field(w)
    local found
    walk(w, function(k) if k.cls.name == "EditableText" then found = k end end)
    return found
end
local function type(w, text) local f = field(w); f.focus, f.text = true, text; return f end

-- The game's own panel for the thing a player points at.
local tooltipClass = class("UMG_TooltipInworld_C")
local UPDATE = "/Game/UI/Popups/UMG_TooltipInworld.UMG_TooltipInworld_C:UpdateToolTip"
objects[UPDATE] = { IsValid = function() return true end }
local tooltip
local function gameWrites(name) tooltip.Name:SetText(FText(name)); tooltip.Description:SetText(FText("A modest crate.")) end
local function newTooltip()
    tooltip = new(tooltipClass)
    tooltip.Name, tooltip.Description = new(classes.TextBlock, tooltip), new(classes.TextBlock, tooltip)
    tooltip.ProjectionActor = new(class("BP_UIProjectionComponent_Tooltip_C"))
    gameWrites("SMALL WOOD CRATE")
    for _, f in ipairs(notify) do f(tooltip) end
end
local function point(at)
    lookedAt = at; tooltip.ProjectionActor.CurrentItem = at; step()
    return tooltip.Name.text, tooltip.Description.text
end
local function click(w, text) button(w, text).checked = true; step(2) end

local FILE, OLD_FILE = "IcarusVanillaPlus_BoxSorting_boxes_Test_1.txt", "IcarusVanillaPlus_BoxSorting/boxes_Test_1.txt"
local function read(p) local f = io.open(p, "rb"); if not f then return nil end local d = f:read("a"); f:close(); return d end
os.remove(FILE)
local checks = 0
local function check(ok, what) checks = checks + 1; if not ok then error("FAILED: " .. what .. "\n" .. table.concat(logs), 2) end end
local function eq(a, b, what) check(a == b, what .. ": got " .. tostring(a) .. ", wanted " .. tostring(b)) end

local chunk = assert(loadfile(SCRIPTS .. "main.lua"))
chunk(); crate2, near, far = NEW(); for _, f in ipairs(notify) do f(crate) end
newTooltip(); later(); step(3)

-- A normal box without a label is left alone.
eq(point(crate), "SMALL WOOD CRATE", "unlabeled normal box keeps the game's title")
local s = openChest(crate); step(2)
eq(#s.InventoryVertBox.kids, 2, "settings are added once")
local column = s.InventoryVertBox
eq(field(column).text or "", "", "starts unlabeled")
check(field(column).hint:find("Unlabeled"), "the empty field says so")
check(selected(column, "NORMAL CONTAINER"), "starts as a normal container")
check(not texts(column):find("SORT NOW"), "no sorting in a normal container")
eq(read(FILE), nil, "opening a box saves nothing")

-- Input box: changing the type moves nothing, not even when closed right after.
near.inv.list[1] = slot("Item_Cooked_Meat", 11)
crate.inv.list[1], crate.inv.list[2] = slot("Item_Cooked_Meat", 17), slot("Item_Wood", 50)
step(8)
click(column, "INPUT BOX")
eq(table.concat(played, " "), "UI_GENERIC_BUTTON_CLICK", "one sound for a click"); click(column, "INPUT BOX"); eq(#played, 2, "also on the current type")
check(selected(column, "INPUT BOX") and not selected(column, "NORMAL CONTAINER"), "input box selected")
check(texts(column):find("Only the type changed", 1, true), "says that nothing moved yet")
closeChest(s); step(3)
local title, about = point(crate)
eq(title, "INPUT BOX (SMALL WOOD CRATE)", "unlabeled input box"); check(about:find("^Configured as an Input Box%. Closing it"), "input description")

s = openChest(near); step(2); column = s.InventoryVertBox
click(column, "SORTED BOX")
check(texts(column):find("Grilled Meat  ×", 1, true), "a sorted box takes what is already in it")
local icons = 0
walk(column, function(k) if k.icon == "T_Meat" then icons = icons + 1 end end)
eq(icons, 1, "with the item's icon")
closeChest(s); step(3)
eq(holds(crate), "Item_Cooked_Meat17 Item_Wood50", "still nothing moved")

-- The game makes and deletes panels all the time. Their names must not pile up until the player
-- points at a labeled box, because looking all of them up at once froze the game for a moment.
do
    local current, source = tooltip, tooltip.ProjectionActor
    lookedAt = nil; step()
    for _ = 1, 300 do
        newTooltip(); tooltip.ProjectionActor = source
        objects[tooltip.path] = nil
        step()
    end
    tooltip = current
    for _, f in ipairs(notify) do f(tooltip) end
    local lookups, findObject = 0, StaticFindObject
    -- Here each deleted panel takes 5 ms to look up.
    function StaticFindObject(p)
        local o = findObject(p)
        if not o then lookups, clock = lookups + 1, clock + 0.005 end
        return o
    end
    lookedAt, tooltip.ProjectionActor.CurrentItem = crate, crate
    local most = 0
    for _ = 1, 40 do local before = lookups; clock = clock + 0.016; tick(); most = math.max(most, lookups - before) end
    StaticFindObject = findObject
    check(lookups > 0 and lookups <= 12, "deleted panels are looked up once, and only the newest: " .. lookups)
    check(most <= 1, "at most one of them in a frame: " .. most)
    eq(point(crate), "INPUT BOX (SMALL WOOD CRATE)", "and the label still shows")
end

-- Pointing at a box is cheap: no inventory is read, and the panels are gone through 10 times a second.
do
    local reads, texts, inventory, name = 0, 0, near.inv.Slots.Slots, tooltip.Name
    local forEach, getText = inventory.ForEach, name.GetText
    inventory.ForEach = function(...) reads = reads + 1; return forEach(...) end
    name.GetText = function(...) texts = texts + 1; return getText(...) end
    eq(point(near), "SORTED BOX (SMALL WOOD CRATE)", "a sorted box says so")
    texts = 0
    for _ = 1, 200 do clock = clock + 0.01; tick() end
    check(texts > 10 and texts <= 21, "the panel is checked 10 times a second, not every frame: " .. texts)
    gameWrites("SMALL WOOD CRATE"); clock = clock + 0.11; tick()
    eq(tooltip.Name.text, "SORTED BOX (SMALL WOOD CRATE)", "the label comes back after the game's own text")
    eq(reads, 0, "pointing reads no inventory")
    local opened = openChest(near); step(2)
    check(reads > 0, "an open box is read")
    closeChest(opened); step(3)
    inventory.ForEach, name.GetText = forEach, getText
end

-- Typing the label in place.
s = openChest(crate); step(2); column = s.InventoryVertBox
local f = type(column, "  Ore\tdrop é  "); step(12)
eq(f.text, "  Ore\tdrop é  ", "nothing touches the text while typing")
f.focus = false; step(3)
eq(f.text, "Ore drop é", "saved and tidied after leaving the field")
check(selected(column, "INPUT BOX"), "label change keeps the type")
type(column, "Ore"); step()
check(not read(FILE):find("\tOre\t", 1, true), "not saved in the middle of typing")
closeChest(s); step()
check(read(FILE):find("\tOre\t", 1, true), "closing the box right after typing saves the label"); step(2)
eq(holds(crate), "Item_Wood50", "closing the box again sorts it"); eq(holds(near), "Item_Cooked_Meat28", "into the box that takes it")

s = openChest(crate); step(2); column = s.InventoryVertBox
check(texts(column):find("Last sort: 1 stack moved, 1 stayed", 1, true), "tells what the last sort did")
type(column, "Drop ä"); step(); closeChest(s); step(3)
check(read(FILE):find("Drop ä", 1, true), "closing the box keeps a typed label")
s = openChest(crate); step(2); column = s.InventoryVertBox
f = type(column, "Drop ö"); step(6)
check(f.focus and read(FILE):find("\tDrop ö\t", 1, true), "a pause in typing saves the label, still in the field")
eq(f.text, "Drop ö", "and leaves the text alone")
f.text = "Drop ä"; step(); closeChest(s); step(3)
title, about = point(crate)
eq(title, "DROP Ä (SMALL WOOD CRATE)", "label before the game's name")
gameWrites("SMALL WOOD CRATE"); hooks.UpdateToolTip(param(tooltip))
eq(tooltip.Name.text, "DROP Ä (SMALL WOOD CRATE)", "back at once when the game writes its own")
gameWrites("SMALL WOOD CRATE"); step(); eq(tooltip.Name.text, "DROP Ä (SMALL WOOD CRATE)", "also without that signal")
title, about = point(near)
eq(title, "SORTED BOX (SMALL WOOD CRATE)", "same panel, other box"); check(about:find("^Configured as a Sorted Box%. Receives"), "sorted description")
title, about = point(crate2)
eq(title .. about, "SMALL WOOD CRATEA modest crate.", "a normal box gets the game's texts back")
point(crate); lookedAt = nil; step(); eq(tooltip.Name.text, "SMALL WOOD CRATE", "restored when looking away")

-- The game leaves old panels behind that claim the same box. The one on the screen can be any of them.
do
    local source, all = tooltip.ProjectionActor, { tooltip }
    for i = 2, 6 do newTooltip(); tooltip.ProjectionActor = source; all[i] = tooltip end
    point(crate)
    for i, t in ipairs(all) do eq(t.Name.text, "DROP Ä (SMALL WOOD CRATE)", "label in panel " .. i) end
    newTooltip(); tooltip.ProjectionActor = source; step()
    eq(tooltip.Name.text, "DROP Ä (SMALL WOOD CRATE)", "label in a panel made while pointing")
    lookedAt = nil; step()
    for i, t in ipairs(all) do eq(t.Name.text, "SMALL WOOD CRATE", "restored in panel " .. i) end
    for _, t in ipairs(all) do objects[t.path] = nil end
end

-- Sorted box: learns what a player puts in, forgets what the player takes off.
s = openChest(near); step(2); column = s.InventoryVertBox
give(near, 2, "Item_Wood", 3); step(8)
check(texts(column):find("Wood  ×", 1, true), "learns a new item")
near.inv.list[1], near.inv.list[3] = slot("Item_Cooked_Meat", 26), slot("Spoiled_Meat", 2); step(8)
check(not texts(column):find("Spoiled", 1, true), "meat that spoils in the open box isn't learned")
give(near, 3, "Spoiled_Meat", 1); step(8)
check(texts(column):find("Spoiled Meat  ×", 1, true), "spoiled meat a player puts in is")
click(column, "Spoiled Meat  ×"); eq(played[#played], "UI_GENERIC_BUTTON_CLOSE", "another sound for removing an item") near.inv.list[1], near.inv.list[3] = slot("Item_Cooked_Meat", 28), slot()
click(column, "Grilled Meat  ×"); step(8)
check(not texts(column):find("Grilled Meat", 1, true), "off the list, and not learned again while it lies there")
closeChest(s); step(3)
crate.inv.list[1] = slot("Item_Cooked_Meat", 5)
s = openChest(crate); step(2); column = s.InventoryVertBox
click(column, "SORT NOW")
eq(holds(crate), "Item_Cooked_Meat5", "only what is listed moves"); eq(holds(near), "Item_Cooked_Meat28 Item_Wood53", "wood arrived")
closeChest(s); step(3)

-- A catch-all comes after the boxes that list the item, and learns nothing.
s = openChest(crate2); step(2); column = s.InventoryVertBox
click(column, "SORTED BOX"); check(texts(column):find("Receives nothing yet", 1, true), "empty list explained")
click(column, "CATCH-ALL FOR LEFTOVER ITEMS")
closeChest(s); step(3)
crate.inv.list[2], crate.inv.list[3] = slot("Item_Wood", 20), slot("Item_Stone", 100)
s = openChest(crate); step(2); closeChest(s); step(3)
eq(holds(crate), "", "all sorted on closing")
eq(holds(near), "Item_Cooked_Meat28 Item_Wood73", "listed first"); eq(holds(crate2), "Item_Cooked_Meat5 Item_Stone100", "the rest")
s = openChest(crate2); step(8)
check(texts(s.InventoryVertBox):find("Receives nothing yet", 1, true), "the rest isn't added to the list")
click(s.InventoryVertBox, "CATCH-ALL FOR LEFTOVER ITEMS"); closeChest(s); step(3)

-- Looked at a box, then sorted something into it: that is not putting it in.
crate2.inv.list[3] = slot(); step(20); s = openChest(crate2); step(2); click(s.InventoryVertBox, "CATCH-ALL FOR LEFTOVER ITEMS"); closeChest(s); step(3)
point(crate2); s = openChest(crate); step(); give(crate, 1, "Item_Stone", 5); step(); closeChest(s); step(2)
s = openChest(crate2); step(8)
check(holds(crate2):find("Item_Stone") and texts(s.InventoryVertBox):find("Receives nothing yet", 1, true), "sorted in, not learned")
click(s.InventoryVertBox, "CATCH-ALL FOR LEFTOVER ITEMS"); closeChest(s); step(3)

-- Spoiled things aren't on the list a new sorted box starts with.
s = openChest(far); step(2); far.inv.list = { slot("Spoiled_Plants", 3), slot("Item_Berry", 1), slot(), slot() }; step(8)
click(s.InventoryVertBox, "SORTED BOX")
check(texts(s.InventoryVertBox):find("Berry  ×", 1, true) and not texts(s.InventoryVertBox):find("Spoiled"), "starts without spoiled things")
click(s.InventoryVertBox, "Berry  ×"); click(s.InventoryVertBox, "NORMAL CONTAINER"); far.inv.list = { slot(), slot(), slot(), slot() }; closeChest(s); step(3)

-- Full boxes, boxes out of range, and sorting on close turned off.
s = openChest(far); step(2); far.inv.list[1] = slot("Item_Stone", 1); step(8); click(s.InventoryVertBox, "SORTED BOX"); closeChest(s); step(3)
for i = 1, 4 do near.inv.list[i] = slot("Item_Wood", i == 1 and 90 or 100) end
crate.inv.list[1], crate.inv.list[2] = slot("Item_Wood", 40), slot("Item_Stone", 7)
s = openChest(crate); step(2); column = s.InventoryVertBox
local n = #played; click(column, "SORT WHEN I CLOSE THIS BOX"); eq(#played, n + 1, "a sound for a tick box") closeChest(s); step(3)
eq(holds(crate), "Item_Wood40 Item_Stone7", "closing doesn't sort when that is off")
title, about = point(crate); check(about:find("^Configured as an Input Box%. SORT NOW"), "the description follows")
s = openChest(crate); step(2); column = s.InventoryVertBox; click(column, "SORT NOW")
eq(holds(crate), "Item_Wood30 Item_Stone7", "what doesn't fit or is out of range stays"); eq(holds(far), "Item_Stone1", "30 m only")
local log = table.concat(logs)
check(log:find("Item_Wood x30 (empty slots in its boxes: 0)", 1, true) and log:find("Item_Stone x7 (on no list)", 1, true), "the log says why")
check(texts(column):find("1 stack moved, 2 stayed", 1, true), "partly moved")

-- A move that loses items stops the sorting.
local shift = pc.OnServer_ShiftItemAuto
near.inv.list[1], near.inv.list[2] = slot("Item_Wood", 1), slot()
crate.inv.list[3] = slot("Item_Wood", 9)
local calls = 0
function pc:OnServer_ShiftItemAuto(from, index) calls = calls + 1; from.list[index + 1] = slot() end
click(column, "SORT NOW"); step(20)
eq(calls, 1, "stops at the first mismatch"); check(texts(column):find("Sorting stopped", 1, true), "and says so")
pc.OnServer_ShiftItemAuto = shift
for i = #logs, 1, -1 do if logs[i]:find("error while sorting") then table.remove(logs, i) end end
closeChest(s); step(3)

-- A normal box with a label gets it in the title, and keeps the game's description.
s = openChest(crate2); step(2); click(s.InventoryVertBox, "NORMAL CONTAINER")
f = type(s.InventoryVertBox, "Spare"); step(); closeChest(s); step(3)
title, about = point(crate2)
eq(title .. "|" .. about, "SPARE (SMALL WOOD CRATE)|A modest crate.", "labeled normal box")

-- The game shows the same window for another box, and for something that isn't one.
s = openChest(crate2); step(2); column = s.InventoryVertBox
f = type(column, string.rep("é", 40)); step(); f.focus = false; step(3)
eq(f.text, string.rep("é", 24), "long labels are cut at 24 characters")
f.focus = true; step(2); s.LinkedActor = crate; step(8)
check(select(2, read(FILE):gsub("\tDrop ä\t", "")) == 1, "text left in the field isn't saved for the next box")
f.focus = false; step(2)
eq(f.text, "Drop ä", "same window, other box"); check(selected(column, "INPUT BOX"), "with its type")
s.LinkedActor = buffalo; step(2)
eq(column.kids[2].visible, 1, "hidden for things that aren't boxes")
s.LinkedActor = crate; step(2)
eq(column.kids[2].visible, 0, "back for a box")
closeChest(s); step(3)

-- A new world, then a restart of the mod: everything comes back from the file.
local function newMap()      -- the game frees all widgets
    for p, o in pairs(objects) do if o.user then o.inViewport = false; objects[p] = nil end end
    objects[tooltip.path] = nil
    world = newWorld(); newTooltip(); step()
end
newMap(); eq(point(crate), "DROP Ä (SMALL WOOD CRATE)", "works after a map change")
for _, m in ipairs({ "tracker", "ui", "store", "panel", "items", "sounds", "lookat", "contents", "sorter", "fonts", "box", "protocol",
    "client", "server" }) do package.loaded[m] = nil end
notify = {}; chunk(); for _, a in ipairs({ crate, crate2, near, far }) do for _, n in ipairs(notify) do n(a) end end
later(); newMap()
eq(point(crate), "DROP Ä (SMALL WOOD CRATE)", "remembered after a restart")
s = openChest(near); step(2)
check(texts(s.InventoryVertBox):find("Wood  ×", 1, true) and not texts(s.InventoryVertBox):find("Meat"), "the list too")
closeChest(s); step(3)
prospect = "Other"; newMap(); eq(point(crate), "SMALL WOOD CRATE", "another prospect has its own boxes")
prospect = "Test:1"; newMap()

s = openChest(crate); step(2); column = s.InventoryVertBox
f = type(column, "  "); step(); f.focus = false; step(3)
eq(f.text, "", "an empty label means unlabeled")
click(column, "NORMAL CONTAINER"); closeChest(s); step(3)
eq(select(2, read(FILE):gsub("\n", "")), 3, "a default box is not kept in the file")

-- A new box in the place of a destroyed one starts with nothing set. Boxes that stay keep theirs.
do
    s = openChest(crate); step(2)
    type(s.InventoryVertBox, "Old"); step(8); closeChest(s); step(3)
    eq(point(crate), "OLD (SMALL WOOD CRATE)", "labeled")
    local id = crate.IcarusUID
    -- A file from before ids were saved gets them once, for the boxes that exist.
    local data = read(FILE)
    check(data:find("\t" .. id .. "\n", 1, true), "the id is saved")
    local file = io.open(FILE, "wb"); file:write((data:gsub("\t[^\t\n]*\n", "\n"))); file:close()
    package.loaded.store = nil
    for _, m in ipairs({ "tracker", "ui", "panel", "items", "sounds", "lookat", "contents", "sorter", "fonts", "box", "protocol", "client", "server" }) do package.loaded[m] = nil end
    notify = {}; chunk(); for _, a in ipairs({ crate, crate2, near, far }) do for _, n in ipairs(notify) do n(a) end end
    later(); newMap()
    eq(point(crate), "OLD (SMALL WOOD CRATE)", "settings without ids still count")
    check(read(FILE):find("\t" .. id .. "\n", 1, true), "and get an id")

    local new = actor(crateClass, crate.x)
    objects[crate.path] = nil
    check(new.IcarusUID ~= id, "the new box has its own id")
    eq(point(new), "SMALL WOOD CRATE", "a new box in the same place has no label")
    s = openChest(new); step(2)
    check(selected(s.InventoryVertBox, "NORMAL CONTAINER"), "and no type")
    type(s.InventoryVertBox, "New"); step(8); closeChest(s); step(3)
    eq(point(new), "NEW (SMALL WOOD CRATE)", "it can get its own label")
    check(not read(FILE):find("\tOld\t", 1, true), "which replaces the old one")
    newMap(); eq(point(new), "NEW (SMALL WOOD CRATE)", "and keeps it after a map change")
    s = openChest(new); step(2); type(s.InventoryVertBox, ""); step(8); closeChest(s); step(3)
    crate = new
end

-- A server without the mod never answers: nothing can be set, and the window says why.
serverHasMod = false; newMap()
eq(point(crate2), "SMALL WOOD CRATE", "nothing without an answer")
s = openChest(crate); step(2)
check(texts(s.InventoryVertBox):find("Loading"), "says it is waiting")
check(not texts(s.InventoryVertBox):find("INPUT BOX"), "no buttons while waiting")
local before = requests; step(20)
check(texts(s.InventoryVertBox):find("doesn't have the box mod", 1, true), "says the server lacks the mod")
check(requests - before <= 5, "asks calmly: " .. requests - before)
closeChest(s); serverHasMod = true; step(12)

-- Files from the version before sorting still load. A damaged file is never overwritten.
local file = io.open(FILE, "wb"); file:write("BP_Wood_Crate_C\t1.0\t2.0\t3.0\tsorted\tmy sorted box\n"); file:close()
package.loaded.store = nil
local Store = require("store"); Store.folder = "IcarusVanillaPlus_BoxSorting"
local old = Store.get("Test:1", { class = "BP_Wood_Crate_C", x = 1, y = 2, z = 3 })
check(old.label == "my sorted box" and old.type == "sorted" and old.auto and not old.rest and not old.items, "old file read")
-- Files from earlier versions are moved: from the mod's folder, left by a crash, or named after
-- the mod's earlier folder.
local kept = read(FILE)
for _, from in ipairs({ OLD_FILE, OLD_FILE .. ".new", FILE .. ".new", "IcarusDumpBox_boxes_Test_1.txt" }) do
    os.remove(FILE); file = io.open(from, "wb"); file:write(kept); file:close()
    package.loaded.store = nil
    Store = require("store"); Store.folder = "IcarusVanillaPlus_BoxSorting"
    eq(Store.get("Test:1", { class = "BP_Wood_Crate_C", x = 1, y = 2, z = 3 }).label, "my sorted box", "read from " .. from)
    eq(read(FILE), kept, "moved out"); eq(read(from), nil, "the old one is gone")
end
file = io.open(OLD_FILE, "wb"); file:write("older"); file:close()
package.loaded.store = nil
Store = require("store"); Store.folder = "IcarusVanillaPlus_BoxSorting"
eq(Store.get("Test:1", { class = "BP_Wood_Crate_C", x = 1, y = 2, z = 3 }).label, "my sorted box", "the kept file wins")
eq(read(OLD_FILE), "older", "the other one is left alone"); os.remove(OLD_FILE)
file = io.open(FILE, "wb"); file:write("nonsense\n"); file:close()
package.loaded.store = nil
Store = require("store"); Store.folder = "IcarusVanillaPlus_BoxSorting"
check(not pcall(Store.set, "Test:1", { class = "A", x = 0, y = 0, z = 0 }, { label = "x", type = "input" }), "damaged file refused")
eq(read(FILE), "nonsense\n", "damaged file left alone")
os.remove(FILE)
for _, l in ipairs(logs) do check(not l:find("not ") and not l:find("didn't") and not l:find("attempt") and not l:find("error"), "unexpected log: " .. l) end
-- Which containers count: those that only store things.
do
    local Box = require("box")
    local function counts(name) return Box.is(new(class(name, base))) end
    for _, name in ipairs({ "BP_Wood_Crate_Flat_C", "BP_Metal_Crate_Medium_C", "BP_Interior_Wood_Cupboard_Small_C",
        "BP_Rustic_Dresser_C", "BP_Homestead_Cabinet_C", "BP_Meta_Crate_Printed_Medium_C", "BP_Med_Cabinet_C" }) do
        eq(counts(name), true, name .. " has the settings")
    end
    for _, name in ipairs({ "BP_Refrigerator_C", "BP_Kitchen_Storage_C", "BP_Food_Trough_C", "BP_Chicken_Coop_Rustic_C",
        "BP_Prop_GrainSack_A_Open_C", "BP_Prop_Crate_Plastic_A_C", "BP_IceBox_C", "BP_ArmourStand_C" }) do
        eq(counts(name), false, name .. " stays as the game made it")
    end
end

io.write(checks, " checks passed\n", table.concat(logs))
