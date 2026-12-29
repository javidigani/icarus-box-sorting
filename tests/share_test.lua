-- Two players and a server, with messages that take time and can get lost. A stand-in for the
-- game, so it can't prove anything about the real one. Run: lua5.4 tests/share_test.lua
package.path = "IcarusVanillaPlus_BoxSorting/Scripts/?.lua;" .. package.path

local function str(s) return { ToString = function() return s end } end
FText, FName = str, str
local function param(v) return { get = function() return v end } end
local function valid(o) o.IsValid = function() return true end return o end

local base = valid({ GetFName = function() return str("BP_DeployableContainerBase_C") end })
local class = valid({ GetFName = function() return str("BP_Wood_Crate_C") end, GetSuperStruct = function() return base end })
local nobody = valid({ OwnedBehaviours = { ForEach = function() end } })
function NotifyOnNewObject() end
function FindAllOf() return {} end
local crate = valid({ GetFullName = function() return "BP_Wood_Crate_C /crate" end, GetComponentByClass = function() return nobody end, GetClass = function() return class end, K2_GetActorLocation = function() return { X = 1, Y = 2, Z = 3 } end })
local objects = { ["/crate"] = crate }
function StaticFindObject(p) return objects[p] or p:find("Proxy_UpdateSignText") and valid({}) or nil end

-- One copy of the mod's modules for each game that takes part.
local hooks
function RegisterHook(name, f) hooks[name:match("[^:]+$")] = f end
local function game()
    for _, m in ipairs({ "tracker", "ui", "store", "box", "contents", "sorter", "protocol", "client", "server" }) do package.loaded[m] = nil end
    hooks = {}
    local g = { client = require("client"), server = require("server"), store = require("store"), hooks = hooks }
    g.log = {}
    g.server.log = function(s) g.log[#g.log + 1] = s end
    g.client.log = g.server.log
    return g
end

local FILE = "IcarusVanillaPlus_BoxSorting_boxes_P.txt"
os.remove(FILE)
local server = game(); server.store.folder = "IcarusVanillaPlus_BoxSorting"; server.server.start()
local queue, now, lose = {}, 0, false
local function player()
    local p = game(); p.client.start()
    local onServer = valid({ HasAuthority = function() return true end })
    function onServer:GetWorld() return { GetAddress = function() return 1 end, GameState = { ReplicatedActiveProspect = { ProspectID = str("P") } } } end
    function onServer:ClientMessage(text, kind)
        queue[#queue + 1] = function() p.hooks.ClientMessage(param(nil), param(str(text)), param(kind)) end
    end
    p.pc = { BP_NetworkProxyComponent = {} }
    function p.pc.BP_NetworkProxyComponent:Proxy_UpdateSignText(text, color, target)
        if lose then return end
        queue[#queue + 1] = function()
            server.hooks.Proxy_UpdateSignText(param({ GetOwner = function() return onServer end }), param(text), param(color), param(target))
        end
    end
    function p.see() local box = p.client.get("/crate"); return box and box.label .. "/" .. box.type end
    function p.set(verb, value) p.client.change(p.pc, "/crate", verb, value, now) end
    return p
end
local function deliver() local q = queue; queue = {}; for _, f in ipairs(q) do f() end end
local a, b = player(), player()
local function run(n) for _ = 1, n do now = now + 0.1; a.client.watch(a.pc, "/crate", now, "get", 2); b.client.watch(b.pc, "/crate", now, "get", 2); deliver() end end

local checks = 0
local function eq(got, want, what)
    checks = checks + 1
    if got ~= want then error(what .. ": got " .. tostring(got) .. ", wanted " .. tostring(want), 2) end
end

eq(a.see(), nil, "nothing before the first answer")
run(3); eq(a.see(), "/normal", "first answer")
a.set("label", "Ores"); eq(a.see(), "Ores/normal", "own change shows at once"); eq(b.see(), "/normal", "not yet for the other")
run(25); eq(b.see(), "Ores/normal", "the other player gets it")
a.set("label", "Wood"); b.set("type", "sorted"); run(25)
eq(a.see(), "Wood/sorted", "label and type changed at once by two players"); eq(b.see(), a.see(), "both see the same")
a.set("label", "Food"); a.set("type", "input"); eq(a.see(), "Food/input", "two quick changes show at once")
now = now + 0.1; deliver(); eq(a.see(), "Food/input", "and don't flicker back"); run(25)
eq(b.see(), "Food/input", "both arrive")
lose = true; a.set("type", "normal"); lose = false; run(45); eq(b.see(), "Food/normal", "a lost message is sent again")
lose = true; a.set("type", "sorted"); run(80); lose = false; run(25); eq(a.see(), "Food/normal", "a change that never arrives is given up")
a.set("type", "nonsense"); a.set("label", "x\ty" .. string.rep("z", 60)); run(25)
eq(b.see(), "x y" .. string.rep("z", 21) .. "/normal", "the server checks what it gets")
a.client.forget(); eq(a.see(), nil, "forgotten with the world"); run(3); eq(a.see(), b.see(), "asked again")
for _, l in ipairs(server.log) do checks = checks + 1; if l:find("error") then error(l) end end

server = game(); server.store.folder = "IcarusVanillaPlus_BoxSorting"; server.server.start()
a.client.forget(); run(3); eq(a.see(), b.see(), "kept after a server restart")
os.remove(FILE)
io.write(checks, " checks passed\n")
