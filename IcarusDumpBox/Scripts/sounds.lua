-- Plays the game's own menu sounds, for clicks in the box settings.

local UI = require("ui")

local Sounds = { log = function(_) end }

local FOLDER = "/Game/FMOD/Events/UI/Generic/"
Sounds.CLICK, Sounds.REMOVE = "UI_GENERIC_BUTTON_CLICK", "UI_GENERIC_BUTTON_CLOSE"

local reported = {}

-- A missing sound is noted in the log once, and nothing else stops working.
function Sounds.play(pc, name)
    local ok, err = pcall(function()
        local path = FOLDER .. name .. "." .. name
        local event = UI.find(path)
        if not event then
            LoadAsset(path)
            event = UI.find(path) or error("the game has no such sound")
        end
        StaticFindObject("/Script/FMODStudio.Default__FMODBlueprintStatics"):PlayEvent2D(pc, event, true)
    end)
    if not ok and not reported[name] then
        reported[name] = true
        Sounds.log("cannot play " .. name .. ": " .. tostring(err))
    end
end

return Sounds
