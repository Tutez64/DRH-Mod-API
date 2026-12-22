Working changelog for the next release. Update it as work lands.
At tag time, copy these sections into the GitHub release notes.

## Added

- `Context.menuButton`: the mod's round button under the game's settings one, in town, in dungeons or both, with its icon.
  - Several mods' share one button, which opens their list on a click or under the mouse, and remembers how the player left it.
  - The player chooses where each shows, or hides it, in the settings of the `api`: a mod needs no option for that.
- `Dictionaries` also takes the game's `Map` and `GMMap`, such as `friendInfos` and `heroById`: `get` gives null for a missing entry, unlike their own `itemFor`.
- `Context.art`: a picture of the game by its file and symbol, without a loader to manage. Using it makes a mod `extends`.
- `Context.save` and `Context.load`: a mod's own data, never left half written when the game stops.
- `Hero.hp`, `maxHp`, `mana` and `maxMana`.
- `State.dungeon`: its displayed name and how many floors it has, between floors and on the results too.
- Mods' key actions with different modifiers share a key: M and Ctrl+Shift+M can be two actions'.

## Improved

- A mod's options and keys are written as safely as `Context.save`.

## Fixed

- `OwnedHero.equipPet` refreshes the town's screens again after a dungeon entered from the world map.

Mods using what is added declare `"api": "1.8"`. See [docs/api.md](docs/api.md) for the details.
