-- Whether a spell is known and off its cooldown. isOnGCD can only be trusted
-- during the cooldown event; outside it, all that is taken from the game is that
-- a cooldown has ended.

local _, ns = ...

local CAST_LOCK = 0.6        -- after a cast, the game may still call it ready

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

-- names: spells sharing one cooldown; any of them known will do.
function ns.newCooldown(names)
    local tracker = {}
    local ready              -- true or false; nil before the first reading
    local lockedUntil = 0
    local seen               -- the ID last cast

    function tracker.id()
        for _, name in ipairs(names) do
            local info = C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(name)
            if info and info.spellID and not isSecret(info.spellID) then return info.spellID end
        end
        if seen and (not IsPlayerSpell or IsPlayerSpell(seen)) then return seen end
    end

    function tracker.read(inEvent)
        if GetTime() < lockedUntil then return end
        local id = tracker.id()
        if not id then
            ready = nil
            return
        end
        local info = C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(id)
        if not info or isSecret(info) then return end
        local active, gcd = info.isActive, info.isOnGCD
        if isSecret(active) then return end
        if not active then
            ready = true
        elseif inEvent then
            if not isSecret(gcd) then ready = gcd and true or false end
        elseif ready == nil then
            ready = false
        end
    end

    function tracker.cast(id)
        seen = id
        ready = false
        lockedUntil = GetTime() + CAST_LOCK
    end

    function tracker.ready()
        return ready == true and tracker.id() ~= nil
    end

    function tracker.describe()
        local id = tracker.id()
        local info = id and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(id)
        local function show(value)
            if isSecret(value) then return "hidden" end
            return tostring(value)
        end
        return ("id=%s, active=%s gcd=%s, reads ready=%s"):format(
            show(id), show(info and info.isActive), show(info and info.isOnGCD), tostring(ready))
    end

    return tracker
end
