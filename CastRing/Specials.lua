-- Special cases: a way for one spell, or one class's spells, to change how the
-- cast looks without the rest of the addon knowing about it. Each lives in its
-- own file under Specials\ and calls ns.special. See Specials\README.md.

local ADDON_NAME, ns = ...
local MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"

local MAX_SPRITES = 400

local module = { list = {}, drawn = {} }
ns.specials = module

local active               -- the special dressing the cast on screen
local humming, sample      -- handles of a cast's sound and of one being auditioned
local pool, used = {}, 0

local layer = CreateFrame("Frame", nil, ns.ring)
layer:SetAllPoints(ns.ring)
layer:SetFrameLevel(ns.ring:GetFrameLevel() + 12)

-- What a special is handed --------------------------------------------------

local ctx = { themes = ns.THEMES }

-- Draws a texture for this frame only. x and y are pixels from the middle of
-- the ring; anything not drawn again next frame disappears.
function ctx:draw(file, x, y, size, color, alpha, rotation, blend)
    if used >= MAX_SPRITES or size <= 0 then return end
    used = used + 1
    local tex = pool[used]
    if not tex then
        tex = layer:CreateTexture(nil, "OVERLAY")
        pool[used] = tex
    end
    tex:SetTexture(MEDIA .. file)
    tex:SetBlendMode(blend or "ADD")
    tex:SetVertexColor(color[1], color[2], color[3])
    tex:SetRotation(rotation or 0)
    tex:SetPoint("CENTER", ns.ring, "CENTER", x, y)
    tex:SetSize(size, size)
    tex:SetAlpha(alpha or 1)
    tex:Show()
    module.drawn[used] = { file, x, y, size, color[1], color[2], color[3], alpha or 1, rotation or 0, blend or "ADD" }
end

local atan2 = math.atan2 or math.atan -- the game has the first, the tests the second

-- A repeatable number from -1 to 1, so a shape holds still until its seed changes.
local function noise(n)
    local v = math.sin(n * 12.9898) * 43758.5453
    return (v - math.floor(v)) * 2 - 1
end

-- A jagged line of lightning from one point to another, for this frame only.
-- piece is the length of each straight part as a share of the ring; longer parts
-- are also thicker. A new seed bends it differently. Returns the corners.
function ctx:lightning(x1, y1, x2, y2, piece, seed, color, alpha)
    local dx, dy = x2 - x1, y2 - y1
    local length = math.sqrt(dx * dx + dy * dy)
    local points = { { x1, y1 } }
    if length <= 0 then return points end
    local count = math.max(1, math.floor(length / (piece * ctx.size) + 0.5))
    local bend = 0.45 * length / count
    for i = 1, count do
        local off = i < count and noise(seed + i * 7.31) * bend or 0
        local x = x1 + dx * i / count - dy / length * off
        local y = y1 + dy * i / count + dx / length * off
        local from = points[i]
        local sx, sy = x - from[1], y - from[2]
        ctx:draw("streak.tga", (x + from[1]) / 2, (y + from[2]) / 2,
            math.sqrt(sx * sx + sy * sy) / 0.8, color, alpha, atan2(sy, sx) - math.pi / 2)
        points[i + 1] = { x, y }
    end
    return points
end

-- The ring, comet, glow and burst.
function ctx:color(color) ns.tint(color) end

-- Knocks the ring off its spot, for this frame's shake. Call it every frame
-- while shaking, ending on 0, 0.
function ctx:offset(x, y) ns.ring:SetPoint("CENTER", ns.anchor, "CENTER", x, y) end

-- The middle circle.
function ctx:core(color) ns.setCore(color) end

local function wipeSprites()
    for i = 1, used do
        pool[i]:Hide()
        module.drawn[i] = nil
    end
    used = 0
end

-- Registering and finding ----------------------------------------------------

function ns.special(spec)
    assert(type(spec.id) == "string", "a special needs an id")
    assert(spec.spells or spec.ids or spec.pattern, spec.id .. " matches no spell")
    assert(not spec.group or spec.variant, spec.id .. " needs a variant name")
    local names = {}
    for _, name in ipairs(spec.spells or {}) do names[name] = true end
    spec.names = names
    module.list[#module.list + 1] = spec
end

local function mine(spec)
    if not spec.class then return true end
    return select(2, UnitClass("player")) == spec.class
end

local function usable(spec) return not spec.broken and mine(spec) end

-- Specials that share a group are variants of each other. The player picks one,
-- or "off" for the standard look; until then the first registered is used.
function module.chosen(group)
    local pick = ns.db.variants and ns.db.variants[group]
    if pick == "off" then return nil end
    local first
    for _, spec in ipairs(module.list) do
        if spec.group == group and usable(spec) then
            if spec.id == pick then return spec end
            first = first or spec
        end
    end
    return first
end

function module.pick(group, id)
    ns.db.variants = ns.db.variants or {}
    ns.db.variants[group] = id
end

-- The groups this character has, in the order registered, with their variants.
function module.groups()
    local list, byName = {}, {}
    for _, spec in ipairs(module.list) do
        if spec.group and usable(spec) then
            local group = byName[spec.group]
            if not group then
                group = { name = spec.group, variants = {} }
                byName[spec.group] = group
                list[#list + 1] = group
            end
            group.variants[#group.variants + 1] = spec
        end
    end
    return list
end

-- The first registered match wins, or the chosen variant from its group.
function module.find(name, spellID)
    if not (ns.db and ns.db.specials) then return nil end
    for _, spec in ipairs(module.list) do
        if usable(spec)
            and (spec.names[name] or (spellID and spec.ids and spec.ids[spellID])
                or (spec.pattern and name and name:find(spec.pattern))) then
            if spec.group then return module.chosen(spec.group) end
            return spec
        end
    end
end

-- Stops a sound that is still playing, with a short fade.
local function silence(handle)
    if handle and StopSound then StopSound(handle, 300) end
end

local function play(file)
    local _, handle = PlaySoundFile(MEDIA .. file, "SFX")
    return handle
end

-- A special may list sounds = { { id, name, file }, ... }, one of which plays
-- as its cast lands. The first is used until the player picks another, or "off".
function module.sound(spec)
    local pick = ns.db.sounds and ns.db.sounds[spec.id]
    if not spec.sounds or pick == "off" then return nil end
    for _, sound in ipairs(spec.sounds) do
        if sound.id == pick then return sound end
    end
    return spec.sounds[1]
end

function module.pickSound(id, sound)
    ns.db.sounds = ns.db.sounds or {}
    ns.db.sounds[id] = sound
end

-- On the sound effects channel, so the game's slider sets the volume.
function module.playSound(spec)
    local sound = ns.db.specialSounds and spec and module.sound(spec)
    if sound then play(sound.file) end
end

-- For the settings window: the sound as the cast would play it, one at a time.
function module.audition(spec)
    module.hush()
    local sound = ns.db.specialSounds and spec and module.sound(spec)
    if sound then sample = play(sound.cast or sound.file) end
end

function module.hush()
    silence(sample)
    sample = nil
end

-- Sample casts for the settings window.
function module.previews()
    local list = {}
    for _, spec in ipairs(module.list) do
        if spec.preview and usable(spec) and (not spec.group or module.chosen(spec.group) == spec) then
            list[#list + 1] = spec.preview
        end
    end
    return list
end

-- Running --------------------------------------------------------------------

-- A faulty special is reported once and then left out, so the cast bar lives on.
local function call(hook, ...)
    local spec = active
    if not (spec and spec[hook]) then return end
    local ok, problem = pcall(spec[hook], ctx, ...)
    if not ok then
        spec.broken = true
        active = nil
        wipeSprites()
        silence(humming)
        ns.bare(false)
        ns.say("special '" .. spec.id .. "' failed and is off until /reload: " .. tostring(problem))
    end
end

-- How long a landed cast takes to fade, if the special on screen says.
function module.lasts()
    return active and active.lasts
end

-- How long an interrupted cast takes to leave, if the special has a look for it.
function module.breaks()
    return active and active.broke and active.breaks
end

-- Whether the standard version of a part ("ring", "motes", "comet" or "burst")
-- is stood down.
function module.replaces(part)
    return active ~= nil and active.replaces ~= nil and active.replaces[part] == true
end

function module.clear()
    wipeSprites()
    active = nil
end

function module.choose(spec)
    silence(humming) -- a new cast cuts off the last one's sound
    humming = nil
    module.clear()
    active = spec
end

local function measure(channel)
    ctx.size = ns.db.size
    ctx.inner = ns.center:GetWidth()
    ctx.channel = channel and true or false
end

-- silent holds back the sound that plays through a cast.
function module.begin(channel, silent)
    if not active then return end
    measure(channel)
    ctx.state = {}
    call("begin")
    local sound = not silent and active and ns.db.specialSounds and module.sound(active)
    if sound and sound.cast then humming = play(sound.cast) end
end

-- progress is the share of the cast's time gone, arc the share of the ring drawn.
function module.update(elapsed, progress, arc)
    if not active then return end
    wipeSprites()
    ctx.arc = arc
    call("update", progress, elapsed)
end

-- kind is "done", "interrupted" or "quiet". silent holds back the sound.
function module.finish(kind, silent)
    if not active then return end
    wipeSprites()
    call("finish", kind)
    if kind == "done" then
        humming = nil -- left to ring out
        if not silent and ns.db.finishFlash then module.playSound(active) end
        return
    end
    silence(humming)
    humming = nil
    if not (kind == "interrupted" and ns.db.interruptFlash and module.breaks()) then
        wipeSprites()
        active = nil
    end
end

-- t runs from 0 to 1 while an interrupted cast leaves.
function module.broke(t, elapsed)
    if not active then return end
    wipeSprites()
    call("broke", t, elapsed)
end

-- t runs from 0 to 1 while a landed cast fades.
function module.outro(t, elapsed)
    if not active then return end
    wipeSprites()
    call("outro", t, elapsed)
end
