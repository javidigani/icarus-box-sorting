-- What the mod counts as a storage box, on the server and on the players' PCs.

local UI = require("ui")

local Box = {}

-- Containers that only store things, by the game's own names without "BP_" and "_C". Anything for
-- food, animals or plants, anything that crafts, props and portable storage are left out on
-- purpose, so the mod saves carrying without automating a whole base. The README has the reasons.
local KINDS = {}
for name in ([[
    Wood_Crate Wood_Crate_Flat Wood_Crate_Medium Wood_Crate_Medium_Flat
    Interior_Wood_Crate_Small Interior_Wood_Crate_Medium Metal_Crate_Small Metal_Crate_Medium
    Meta_Crate_Printed_Medium Meta_Crate_Printed_Medium_Prototype
    Wood_Cupboard_Small Wood_Cupboard Interior_Wood_Cupboard_Small Interior_Wood_Cupboard
    Metal_Cupboard_Small Metal_Cupboard
    Homestead_Cabinet Homestead_Cabinet_LRG Med_Cabinet Bunker_Locker

    Rustic_Bookshelf Rustic_Cabinet Rustic_Dresser
    Rustic_NightStand_A Rustic_NightStand_B Rustic_NightStand_C Rustic_NightStand_D Rustic_NightStand_E
    Rustic_Wardrobe_A Rustic_Wardrobe_B Rustic_Wardrobe_C Rustic_WardrobeNarrow_A Rustic_WardrobeNarrow_B
    Carved_Bookshelf Carved_DisplayCabinet Carved_Dresser
    Carved_Nightstand_A Carved_Nightstand_B Carved_Nightstand_C Carved_Nightstand_D Carved_Nightstand_E
    Carved_Wardrobe_A Carved_Wardrobe_B Carved_WardrobeNarrow_A Carved_WardrobeNarrow_B
    Metal_Bookshelf Metal_Display_Cabinet Metal_Dresser Metal_Nightstand Metal_Wardrobe
    Brutalist_Bookshelf Brutalist_Cabinet Brutalist_Dresser Brutalist_Nightstand
    Brutalist_Wardrobe Brutalist_Wardrobe2
    Gold_Bookshelf Gold_Dresser Gold_Nightstand Gold_Safe Gold_Vault Gold_Wardrobe
]]):gmatch("%S+") do KINDS["BP_" .. name .. "_C"] = true end

function Box.is(actor)
    local class = actor:GetClass()
    return UI.valid(class) and KINDS[class:GetFName():ToString()] == true
end

-- How store.lua knows a box: its kind, its place and the number the game gives it. The game keeps
-- that number in its save, and a box that is built later gets another one.
function Box.identity(actor)
    local at, number = actor:K2_GetActorLocation(), actor.IcarusUID
    return { class = actor:GetClass():GetFName():ToString(), x = at.X, y = at.Y, z = at.Z,
        id = math.type(number) == "integer" and number > 0 and number or nil }
end

return Box
