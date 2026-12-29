-- Totem facts. Radius and duration here are only fallbacks: the addon prefers
-- the spell's own description and the durations the game reports.
local _, ns = ...

-- The game's totem slot numbers.
local FIRE, EARTH, WATER, AIR = 1, 2, 3, 4

-- Keyed by English spell name, which every rank shares. buffs lists the aura
-- each rank puts on you; totems without it can only be range-checked by position.
ns.TOTEMS = {
    ["Searing Totem"]           = { slot = FIRE, duration = 55, radius = 20 },
    ["Magma Totem"]             = { slot = FIRE, duration = 20, radius = 8 },
    ["Fire Nova Totem"]         = { slot = FIRE, duration = 5, radius = 10 },
    ["Flametongue Totem"]       = { slot = FIRE, duration = 300, radius = 30,
        ids = { 8227, 8249, 10526, 16387 }, buffs = { 8230, 8250, 10521, 15036 } },
    ["Frost Resistance Totem"]  = { slot = FIRE, duration = 300, radius = 30,
        ids = { 8181, 10478, 10479 }, buffs = { 8182, 10476, 10477 } },

    ["Strength of Earth Totem"] = { slot = EARTH, duration = 300, radius = 30,
        ids = { 8075, 8160, 8161, 10442, 25361 }, buffs = { 8076, 8162, 8163, 10441, 25362 } },
    ["Stoneskin Totem"]         = { slot = EARTH, duration = 300, radius = 30,
        ids = { 8071, 8154, 8155, 10406, 10407, 10408 }, buffs = { 8072, 8156, 8157, 10403, 10404, 10405 } },
    ["Earthbind Totem"]         = { slot = EARTH, duration = 45, radius = 10 },
    ["Stoneclaw Totem"]         = { slot = EARTH, duration = 15, radius = 8 },
    ["Tremor Totem"]            = { slot = EARTH, duration = 300, radius = 30 },

    ["Healing Stream Totem"]    = { slot = WATER, duration = 300, radius = 30,
        ids = { 5394, 6375, 6377, 10462, 10463 }, buffs = { 5672, 6371, 6372, 10460, 10461 } },
    ["Mana Spring Totem"]       = { slot = WATER, duration = 300, radius = 30,
        ids = { 5675, 10495, 10496, 10497 }, buffs = { 5677, 10491, 10493, 10494 } },
    ["Fire Resistance Totem"]   = { slot = WATER, duration = 300, radius = 30,
        ids = { 8184, 10537, 10538 }, buffs = { 8185, 10534, 10535 } },
    ["Poison Cleansing Totem"]  = { slot = WATER, duration = 300, radius = 30 },
    ["Disease Cleansing Totem"] = { slot = WATER, duration = 300, radius = 30 },
    ["Mana Tide Totem"]         = { slot = WATER, duration = 12, radius = 30 },

    ["Windfury Totem"]          = { slot = AIR, duration = 300, radius = 30,
        ids = { 8512, 10613, 10614 }, buffs = { 8515, 10609, 10612 } },
    ["Grace of Air Totem"]      = { slot = AIR, duration = 300, radius = 30,
        ids = { 8835, 10627, 25359 }, buffs = { 8836, 10626, 25360 } },
    ["Grounding Totem"]         = { slot = AIR, duration = 45, radius = 30,
        ids = { 8177 }, buffs = { 8178 } },
    ["Nature Resistance Totem"] = { slot = AIR, duration = 300, radius = 30,
        ids = { 10595, 10600, 10601 }, buffs = { 10596, 10598, 10599 } },
    ["Windwall Totem"]          = { slot = AIR, duration = 300, radius = 30,
        ids = { 15107, 15111, 15112 }, buffs = { 15108, 15109, 15110 } },
    ["Sentry Totem"]            = { slot = AIR, duration = 300, radius = 30 },
}

-- Totems whose buffs do not stack: only one of them is on you at a time, so a
-- missing buff says nothing about range while the other is standing.
local flame, wind = ns.TOTEMS["Flametongue Totem"], ns.TOTEMS["Windfury Totem"]
flame.rival, wind.rival = wind, flame

local eitherBuff = {}
for _, totem in ipairs({ flame, wind }) do
    for _, id in ipairs(totem.buffs) do eitherBuff[#eitherBuff + 1] = id end
end
flame.either, wind.either = { buffs = eitherBuff }, { buffs = eitherBuff }

-- The same entries by spell ID, so buff totems work in any client language.
ns.BY_ID = {}
for name, totem in pairs(ns.TOTEMS) do
    totem.name = name
    for _, id in ipairs(totem.ids or {}) do ns.BY_ID[id] = totem end
end
