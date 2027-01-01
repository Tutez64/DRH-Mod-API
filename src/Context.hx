package mods.api;

import modding.ModContext;
import mods.api._internal.Art;
import mods.api._internal.DataFile;
import mods.api._internal.Hub;
import mods.api._internal.MenuButtons;
import mods.api.dungeon.ChatMessage;
import mods.api.dungeon.Dungeon;
import mods.api.dungeon.Floor;
import mods.api.dungeon.Hero;
import mods.api.dungeon.Monster;
import mods.api.settings.Keys;
import mods.api.settings.Settings;
import openfl.display.MovieClip;
import openfl.display.Sprite;
import openfl.geom.Point;

/**
 * What `init` and `ready` receive.
 *
 * Each `on...` subscribes a handler to an event and returns its `Subscription`. A null handler is refused.
 *
 * Order: `init`, `onTablesLoaded`, `ready`, then everything else. A hero and a monster always come
 * after their floor. Town has neither. A monster's events hand it copied at that moment: tell one from
 * another by its `id`.
 *
 * @since 1.0
 */
class Context {
	/**
	 * This mod's layer, an OpenFL `Sprite` above the game and its letterbox, stacked in load order.
	 * Removed if the mod fails.
	 */
	public var overlay(get, never):Sprite;

	/**
	 * This mod's `Resources/` folder, absolute and without a trailing slash: its own files, such as
	 * `BitmapData.fromFile(resources + "/icon.png")`, the only ones its release holds besides its code.
	 * They never replace the game's.
	 */
	public var resources(get, never):String;

	/**
	 * This mod's folder to write in, absolute and without a trailing slash, created on first read:
	 * anything it keeps, `save` and `load` being the simplest way. Kept when the mod is updated or
	 * uninstalled. Its `settings.json` is the `api`'s, for `Settings` and `Keys`.
	 */
	public var data(get, never):String;

	/** The live game, shared by every mod. */
	public var state(get, never):State;

	/** Size of the game's view in overlay coordinates; 0 before `ready`. */
	public var viewWidth(get, never):Float;
	public var viewHeight(get, never):Float;

	/**
	 * This mod's options, shown in the game's settings menu.
	 * @since 1.3
	 */
	public var settings(get, never):Settings;

	/**
	 * This mod's key actions, which the player rebinds.
	 * @since 1.3
	 */
	public var keys(get, never):Keys;

	/** The core this context wraps: [beyond the `api`](#beyond-the-api). */
	public var core(default, null):ModContext;

	var heldSettings:Null<Settings>;

	var heldKeys:Null<Keys>;

	@:allow(mods.api.Mod)
	function new(core:ModContext) {
		this.core = core;
	}

	function get_overlay():Sprite {
		return core.overlay;
	}

	function get_resources():String {
		return core.resources;
	}

	function get_data():String {
		return core.data;
	}

	function get_state():State {
		return Hub.state;
	}

	function get_viewWidth():Float {
		return core.viewWidth;
	}

	function get_viewHeight():Float {
		return core.viewHeight;
	}

	function get_settings():Settings {
		if (heldSettings == null)
			heldSettings = new Settings(core);
		return heldSettings;
	}

	function get_keys():Keys {
		if (heldKeys == null)
			heldKeys = new Keys(core);
		return heldKeys;
	}

	/**
	 * Keeps `value` under that name, for `load` to give back in this run or a later one: a number, a text,
	 * a boolean, null, an array or an anonymous object of those. It is `<name>.json` in `data`, written so
	 * that a game stopped meanwhile leaves the old value or the new one, never a part. Written at once: on
	 * a change, not at each frame. False, and logged, when the file could not be written.
	 *
	 * A name is made of letters, digits, `_` and `-`; `settings` is the `api`'s.
	 * @since 1.8
	 */
	public function save(name:String, value:Dynamic):Bool {
		var path = file(name);
		try {
			DataFile.write(path, value);
			return true;
		} catch (e:Dynamic) {
			log("save: could not write " + name + ".json: " + Std.string(e));
			return false;
		}
	}

	/**
	 * What `save` kept under that name, null for nothing. A file the mod wrote itself as `<name>.json` in
	 * `data` is read too. The player can change it or remove it: check what it holds.
	 * @since 1.8
	 */
	public function load(name:String):Dynamic {
		return DataFile.read(file(name), function(message) log("load: " + message));
	}

	function file(name:String):String {
		if (name == null || !~/^[A-Za-z0-9_-]+$/.match(name) || name.toLowerCase() == "settings")
			throw "save and load: not a name for a file: " + name;
		return data + "/" + name + ".json";
	}

	/**
	 * A picture of the game: the symbol of that name in one of its files, such as `popup` in
	 * `Resources/Art2D/UI/db_UI_town.swf`. `ready` receives a new clip each time, the mod's to place,
	 * scale, stop or take apart, or null when the game has none by that name. It is called at once when the
	 * game has the file in memory, later otherwise, and no more once the mod failed. The `api` does the
	 * loading: there is nothing to destroy. From `ready` on.
	 *
	 * The game's files are [beyond the `api`](#beyond-the-api): using this makes the mod `extends`. A later
	 * DRH may rename a picture, change it or drop it: on null, the mod does without.
	 * @since 1.8
	 */
	public function art(swf:String, symbol:String, ready:Null<MovieClip>->Void):Void {
		Art.give(core, swf, symbol, ready);
	}

	/**
	 * Where a point of the dungeon is on `overlay` now, to draw there. It moves with the camera, so ask at
	 * each frame. For a hero or a monster, `placeOf` follows it better. Null without a floor.
	 * @since 1.9
	 */
	public function toOverlay(x:Float, y:Float):Null<Point> {
		return Hub.toOverlay(overlay, x, y);
	}

	/**
	 * Where the hero or the monster of that `id` is drawn on `overlay` now, at its feet: to draw by it, at
	 * each frame. Its `x` and `y` are where the game has it, which the picture follows a little later.
	 * Null once it is gone.
	 * @since 1.9
	 */
	public function placeOf(id:UInt):Null<Point> {
		return Hub.placeOf(overlay, id);
	}

	/** Writes `mod <id>: <message>` to the game's log, and to the output of `--run-mod`. */
	public function log(message:String):Void {
		core.log(message);
	}

	/**
	 * Whether the mod of that id runs: enabled, started, and not failed since. Ask from `ready` on: in
	 * `init`, a mod that starts after this one is not there yet.
	 * @since 1.5
	 */
	public function isActive(id:String):Bool {
		return Hub.active(id);
	}

	/**
	 * Adds the mod's round button under the game's settings one, for a window of the mod's. One for a
	 * mod: it goes by the mod's name, and a second is refused. `icon` draws its picture
	 * (`MenuButton.icon`), null until the mod has its art. `places` is where it makes sense,
	 * `MenuButton.TOWN`, `MenuButton.DUNGEONS` or both: the player picks among them, or hides it. Add it
	 * in `init`.
	 * @since 1.8
	 */
	public function menuButton(icon:Null<Sprite->Void>, places:Array<String>):MenuButton {
		return MenuButtons.add(core, icon, places);
	}

	/**
	 * The game's tables are in, the account is not read against them yet. Before `ready`, so subscribe
	 * in `init`.
	 */
	public function onTablesLoaded(handler:Void->Void):Subscription {
		return Hub.listen(core, Hub.TABLES_LOADED, handler == null ? null : function(_:Dynamic) handler());
	}

	/** Town entered, including a return from a dungeon. */
	public function onTownEnter(handler:Void->Void):Subscription {
		return Hub.listen(core, Hub.TOWN_ENTER, handler == null ? null : function(_:Dynamic) handler());
	}

	/** Town left. */
	public function onTownExit(handler:Void->Void):Subscription {
		return Hub.listen(core, Hub.TOWN_EXIT, handler == null ? null : function(_:Dynamic) handler());
	}

	/** A dungeon floor starts, its grid built and its `map` set (its art may still be loading). */
	public function onFloorEnter(handler:Floor->Void):Subscription {
		return Hub.listen(core, Hub.FLOOR_ENTER, handler);
	}

	/** A dungeon floor ends. */
	public function onFloorExit(handler:Floor->Void):Subscription {
		return Hub.listen(core, Hub.FLOOR_EXIT, handler);
	}

	/**
	 * A hero, local or of another player, is on a dungeon floor and ready. Always after its floor's
	 * `onFloorEnter`.
	 */
	public function onHeroSpawned(handler:Hero->Void):Subscription {
		return Hub.listen(core, Hub.HERO_SPAWNED, handler);
	}

	/** A hero leaves the floor. It still reads in the handlers, empty after them. */
	public function onHeroDespawned(handler:Hero->Void):Subscription {
		return Hub.listen(core, Hub.HERO_DESPAWNED, handler);
	}

	/**
	 * The hit points of a hero on the floor changed, down or up. At 0, it is down. The server's
	 * correction just after `onHeroSpawned` is not told: see `Hero.hp`.
	 * @since 1.9
	 */
	public function onHeroHurt(handler:Hero->Void):Subscription {
		return Hub.listen(core, Hub.HERO_HURT, handler);
	}

	/**
	 * A player of the dungeon writes in the chat, the local one included.
	 * @since 1.9
	 */
	public function onChat(handler:ChatMessage->Void):Subscription {
		return Hub.listen(core, Hub.CHAT, handler);
	}

	/**
	 * The results of the dungeon are in, `Dungeon.won` with them: once for a dungeon, before its end screen
	 * shows. Not for one the player leaves before, which only ends in town.
	 * @since 1.9
	 */
	public function onDungeonEnd(handler:Dungeon->Void):Subscription {
		return Hub.listen(core, Hub.DUNGEON_END, handler);
	}

	/**
	 * An enemy of the heroes, as `Floor.monsters` lists them, is ready on the floor. Always after its
	 * floor's `onFloorEnter`.
	 * @since 1.5
	 */
	public function onMonsterSpawned(handler:Monster->Void):Subscription {
		return Hub.listen(core, Hub.MONSTER_SPAWNED, handler);
	}

	/**
	 * The hit points of a monster told as spawned changed, down or up.
	 * @since 1.5
	 */
	public function onMonsterHurt(handler:Monster->Void):Subscription {
		return Hub.listen(core, Hub.MONSTER_HURT, handler);
	}

	/**
	 * A monster told as spawned died or left, or its floor ends: once for each, before its floor's
	 * `onFloorExit`.
	 * @since 1.5
	 */
	public function onMonsterDespawned(handler:Monster->Void):Subscription {
		return Hub.listen(core, Hub.MONSTER_DESPAWNED, handler);
	}

	/**
	 * A key goes down, with its OpenFL key code: once per press, not for a held key's repeats, not while
	 * a text field such as the chat has focus. Return true to keep the key: the game never sees that
	 * press, neither its own shortcuts (Enter opening the chat) nor OpenFL's (Tab moving the focus), nor
	 * its repeats and release. For the keys of a mod's own window while it is open, such as Enter and
	 * Escape: a shortcut is a key action of `Keys`.
	 */
	public function onKeyDown(handler:UInt->Bool):Subscription {
		return Hub.listen(core, Hub.KEY_DOWN, handler);
	}
}
