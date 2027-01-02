# forever-addons

Shaman addons for WoW Forever (interface 16001), and one for quests that any
class can use. Built for a Skyborne Shaman, on the English client.

| Addon | What it does | Commands |
|---|---|---|
| **SpiritSight** | Turns the world moonlit while you are in Ghost Wolf | `/sight` |
| **TotemCross** | Totems and whether they reach you, weapon imbue, Lightning Shield charges, Stormstrike cooldown and debuff, shocks and Fire Nova ready, Maelstrom Weapon, Lightning Shield firing, Windfury procs, Ghost Wolf | `/tc` |
| **CastRing** | A radial cast bar with an elemental symbol and cast effects, plus a half-ring swing timer | `/cr` |
| **MiniQ** | White and blue quest progress messages at the top of the screen, and a compact quest list in place of the game's, with your zone's quests first and other zones' greyed and folded, that folds faraway quests | `/mq` |

## Install

Copy the addon folders you want (`SpiritSight`, `TotemCross`, `CastRing`,
`MiniQ`) into
`World of Warcraft\_forever_\Interface\AddOns`, then restart the game.

To work on them, link each folder there instead (PowerShell):

```powershell
New-Item -ItemType Junction -Path "<AddOns>\CastRing" -Target "<repo>\CastRing"
```

`/reload` picks up edits. New files need a full restart.

## Limits

The game hides some combat information from addons, such as buffs and totem
details. Where that happens, the addons estimate or show less.

## Development

The textures are generated with Node, from the repo root:

```sh
node tools/make_textures.js         # SpiritSight
node tools/make_totem_textures.js   # TotemCross
node tools/make_cast_textures.js    # CastRing
node tools/make_cast_sounds.js      # CastRing sounds (npm install in tools/ first)
node tools/make_quest_textures.js   # MiniQ
```

The tests run each addon against a stand-in for the game's API. They do not
replace trying it in game.

```sh
cd tests
npm install
npm test
```

## License

MIT, see [LICENSE](LICENSE).
