# Special cases

A special changes how one spell, or a set of spells, looks while it casts. The
rest of CastRing knows nothing about any particular one.

## Adding one

1. Create `Specials/<Name>.lua` calling `ns.special{...}`. `ShamanCall.lua` is
   a full example.
2. Add `Specials\<Name>.lua` to `CastRing.toc`, after `Specials.lua`.
3. `cd tests && npm test`. The tests load every file in the toc and run each
   special with a `preview` through a whole cast.
4. Look at it: `node preview_special.js "Spell Name" ["Variant"]` writes stills to
   `tests/out/`.
5. In game, restart (new file), then `/cr try Spell Name`, or open `/cr` >
   Specials to pick a variant and watch it.

## Fields

| Field | Meaning |
|---|---|
| `id` | Required. Used in error messages. |
| `spells` | List of English spell names. |
| `pattern` | Lua pattern matched against the spell name. |
| `ids` | `{ [spellID] = true }`. |
| `group` | The spell's name as shown on the settings window's Specials page. Specials with the same group are variants; the first in the toc is the default. |
| `variant` | Required with `group`: this variant's name. |
| `class` | Class token such as `"SHAMAN"`. Omit for all classes. |
| `preview` | `{ "Spell Name", seconds }`, or `{ "Spell Name", instant = true }`, shown in the settings window. |
| `replaces` | `{ ring = true, motes = true, comet = true, burst = true }`: standard parts to leave out. `ring` takes the ring, middle and glow with it. |
| `lasts` | Seconds a landed cast takes to fade, in place of 0.35. |
| `breaks` | Seconds an interrupted cast takes to leave, with a `broke` hook. |
| `sounds` | `{ { id, name, file, cast }, ... }`, MP3s in `Media/`. `cast` is optional: it plays from the start of a cast and is cut off if the cast does not land. `file` plays as the cast lands; the first is the default. Listed with an Off button under the spell's row on the Specials page, so it needs a `group`. Room for three. |
| `look` | `{ color = rgb, core = rgb, symbol = "bolt.tga" }` in place of the spell's usual dress. No `symbol` gives a bare orb. |

At least one of `spells`, `pattern`, `ids` is required. The first registered
match wins, or, if it has a `group`, the variant picked for that group. Variants
should match the same spells and share a `preview`. A row on the Specials page
has room for three variants and Off.

## Sounds

Sounds are synthesized by `tools/make_cast_sounds.js` (`npm install` in `tools/`
once), which also writes WAV copies and a waveform picture to `tests/out/`. The
core plays them: no hook is needed. They follow the game's effects volume, and
stay silent while the settings window loops its samples.

## Hooks

All optional. Colors are `{ r, g, b }` from 0 to 1.

| Hook | When |
|---|---|
| `begin(ctx)` | The cast starts. Set up `ctx.state`. |
| `update(ctx, progress, elapsed)` | Every frame. `progress` is time gone, 0 to 1. |
| `finish(ctx, kind)` | `"done"`, `"interrupted"` or `"quiet"`. |
| `outro(ctx, t, elapsed)` | While a landed cast fades, `t` 0 to 1. |
| `broke(ctx, t, elapsed)` | While an interrupted cast leaves, `t` 0 to 1. Needs `breaks`; not run with the interrupt flash off. |

An instant spell gets `begin`, `finish("done")` and `outro`, with no `update`.
A channel's `progress` still runs 0 to 1; `ctx.channel` is true.

## ctx

| | |
|---|---|
| `ctx:draw(file, x, y, size, color, alpha, rotation, blend)` | A texture from `Media/`, for this frame only. `x`, `y` from the ring's middle. |
| `ctx:lightning(x1, y1, x2, y2, piece, seed, color, alpha)` | A jagged line, for this frame only. `piece` is the length of each part as a share of the ring (longer is thicker). A new `seed` reshapes it. Returns the corner points. |
| `ctx:offset(x, y)` | Moves the ring off its spot, to shake it. End on `0, 0`. |
| `ctx:color(color)` | Ring, comet, glow and burst. |
| `ctx:core(color)` | The middle circle. |
| `ctx.size`, `ctx.inner` | Diameters of the ring and the middle circle. Scale by these. |
| `ctx.arc` | Share of the ring drawn (eased). |
| `ctx.themes` | The element colors from `Themes.lua`. |
| `ctx.state` | A table that lasts for this cast. |

A hook that errors is reported in chat and that special is switched off until
`/reload`. Under the client's restrictions (see the `wow-forever-api` skill) a
special should work from these arguments and not read combat data.
