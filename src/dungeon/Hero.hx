package mods.api.dungeon;

import distributedObjects.HeroGameObject;
import mods.api.account.Weapon;

/**
 * A hero on a dungeon floor. Fields read the live hero and go empty after the `onHeroDespawned`
 * handlers.
 *
 * @since 1.0
 */
class Hero {
	/** The hero's object id on the floor, not an account. */
	public var id(default, null):UInt;

	/** True for the local player's hero. */
	public var local(default, null):Bool;

	/** Its player; null only if the game sent no account for it. */
	public var player(default, null):Null<Player>;

	/** The hero class: the game's id and the name it shows. */
	public var classId(get, never):UInt;
	public var className(get, never):String;

	public var level(get, never):UInt;

	/**
	 * How many times the hero ascended: the number in its star. 0 for a hero that never did.
	 * @since 1.4
	 */
	public var ascension(get, never):UInt;

	/**
	 * World position; 0 once gone.
	 * @since 1.1
	 */
	public var x(get, never):Float;
	public var y(get, never):Float;

	/**
	 * Hit points and mana left, and the most the hero can have now, its buffs counted. `hp` is 0 while
	 * the hero is down. At `onHeroSpawned`, `hp` and `mana` may be wrong, even 0 or above the most, when
	 * the hero joins a floor under way: the server corrects them in the next instant. Read them when you
	 * draw them.
	 * @since 1.8
	 */
	public var hp(get, never):UInt;
	public var maxHp(get, never):UInt;
	public var mana(get, never):UInt;
	public var maxMana(get, never):UInt;

	/** Equipped weapons by slot, empty slots left out. A copy. */
	public var weapons(get, never):Array<Weapon>;

	var hero:HeroGameObject;

	/** What listens to its hit points, and the ones last told. */
	@:allow(mods.api._internal.Hub)
	var listener:Dynamic;

	@:allow(mods.api._internal.Hub)
	var toldHp:UInt = 0;

	@:allow(mods.api._internal.Hub)
	function new(hero:HeroGameObject, local:Bool, player:Null<Player>) {
		this.hero = hero;
		this.local = local;
		this.player = player;
		id = hero.id;
	}

	/** At `heroDespawned`, before its handlers: the player keeps what was last read and is no longer on it. */
	@:allow(mods.api._internal.Hub)
	function leave():Void {
		if (player != null && player.hero == this)
			player.setHero(null);
	}

	/** After the `heroDespawned` handlers: fields read empty from there on. */
	@:allow(mods.api._internal.Hub)
	function detach():Void {
		hero = null;
	}

	/** The game object while it is still there. */
	function live():Null<HeroGameObject> {
		return hero != null && !hero.isDestroyed ? hero : null;
	}

	function get_classId():UInt {
		var live = live();
		return live == null ? 0 : live.type;
	}

	function get_className():String {
		var live = live();
		var gm = live == null ? null : live.gMHero;
		return gm == null || gm.Name == null ? "" : gm.Name;
	}

	function get_level():UInt {
		var live = live();
		return live == null ? 0 : live.level;
	}

	function get_ascension():UInt {
		var live = live();
		return live == null ? 0 : live.ascensionLevel;
	}

	function get_x():Float {
		var live = live();
		return live == null ? 0 : live.position.x;
	}

	function get_y():Float {
		var live = live();
		return live == null ? 0 : live.position.y;
	}

	function get_hp():UInt {
		var live = live();
		return live == null ? 0 : live.hitPoints;
	}

	function get_maxHp():UInt {
		var live = live();
		return live == null ? 0 : Std.int(live.maxHitPoints);
	}

	function get_mana():UInt {
		var live = live();
		return live == null ? 0 : live.manaPoints;
	}

	function get_maxMana():UInt {
		var live = live();
		return live == null ? 0 : Std.int(live.maxManaPoints);
	}

	function get_weapons():Array<Weapon> {
		var out:Array<Weapon> = [];
		var live = live();
		var details = live == null ? null : @:privateAccess live.mWeaponDetails;
		if (details == null)
			return out;
		for (slot in 0...details.length) {
			var detail = details[slot];
			if (detail == null || detail.type == 0)
				continue;
			out.push(Weapon.read(slot, detail.type, 0, detail.power, detail.requiredlevel, detail.rarity, detail.modifier1, detail.modifier2,
				detail.legendarymodifier));
		}
		return out;
	}
}
