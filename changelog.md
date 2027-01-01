Working changelog for the next release. Update it as work lands.
At tag time, copy these sections into the GitHub release notes.

## Added

- `Player.left`: whether a player left the dungeon, which a null `hero` does not tell: nobody has one between two floors.
- `Context.onDungeonEnd`, `Dungeon.ended` and `Dungeon.won`: the results are in, and whether it is a victory.
- `Context.onChat`: a player writes in the dungeon's chat, with their name and their text apart.
- `Context.onHeroHurt`: a hero's hit points changed, down or up, as `onMonsterHurt` tells for the monsters.
- `Context.placeOf` and `Context.toOverlay`: where a hero, a monster or a point of the dungeon is on the overlay, to draw by it.

## Improved

- The round buttons show on the dungeon's end screen too, where it covered them.

Mods using what is added declare `"api": "1.9"`. See [docs/api.md](docs/api.md) for the details.
