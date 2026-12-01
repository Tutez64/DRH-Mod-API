Working changelog for the next release. Update it as work lands.
At tag time, copy these sections into the GitHub release notes.

## Added

- `Settings.button` takes a `description`, last and optional, which the game shows under the button's label as it does for the other options. DRH 20 and later show it; earlier ones show the button without it.

## Changed

- On DRH 20 and later, a button is the game's own action row, as Controller bindings is: the same look, its caption on a button as wide as the game's. A caption is a word or two.
- The reference no longer says that `viewWidth` and `viewHeight` change with the window: the game scales the overlay with its view, so they stay the same at any window size.

Mods using what is added declare `"api": "1.7"`. See [docs/api.md](docs/api.md) for the details.
