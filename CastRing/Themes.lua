-- Which symbol and color each spell wears. Keys are English spell names;
-- anything not listed shows its own spell icon.
local _, ns = ...

ns.THEMES = {
    lightning = { symbol = "bolt.tga",  color = { 0.66, 0.50, 1.00 } },
    water     = { symbol = "drop.tga",  color = { 0.20, 0.55, 1.00 } },
    fire      = { symbol = "flame.tga", color = { 1.00, 0.32, 0.12 } },
    frost     = { symbol = "frost.tga", color = { 0.55, 0.85, 1.00 } },
    earth     = { symbol = "rock.tga",  color = { 0.55, 0.80, 0.25 } },
    air       = { symbol = "wind.tga",  color = { 0.86, 0.90, 1.00 } },
    wolf      = { symbol = "wolf.tga",  color = { 0.72, 0.88, 1.00 } },
}
ns.OTHER_COLOR = { 0.95, 0.78, 0.35 } -- ring color around a plain spell icon

local SPELLS = {
    lightning = { "Lightning Bolt", "Chain Lightning", "Lightning Shield" },
    water = { "Healing Wave", "Lesser Healing Wave", "Chain Heal", "Water Shield",
        "Water Walking", "Water Breathing", "Ancestral Spirit", "Cure Poison", "Cure Disease" },
    fire = { "Flametongue Weapon", "Flame Shock" },
    frost = { "Frostbrand Weapon", "Frost Shock" },
    earth = { "Rockbiter Weapon", "Earth Shock", "Earth Shield" },
    air = { "Windfury Weapon", "Astral Recall", "Far Sight" },
    wolf = { "Ghost Wolf" },
}

ns.BY_NAME = {}
for theme, names in pairs(SPELLS) do
    for _, name in ipairs(names) do ns.BY_NAME[name] = theme end
end
