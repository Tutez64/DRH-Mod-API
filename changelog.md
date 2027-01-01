Working changelog for the next release. Update it as work lands.
At tag time, copy these sections into the GitHub release notes.

## Added

- `Player.left`: whether a player left the dungeon, which a null `hero` does not tell: nobody has one between two floors.
- `Context.onDungeonEnd`, `Dungeon.ended` and `Dungeon.won`: the results are in, and whether it is a victory.

Mods using what is added declare `"api": "1.9"`. See [docs/api.md](docs/api.md) for the details.
