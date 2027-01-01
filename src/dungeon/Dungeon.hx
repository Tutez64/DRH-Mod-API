package mods.api.dungeon;

import distributedObjects.DistributedDungeonFloor;
import facade.GameMasterLocale;

/**
 * The dungeon in progress: `State.dungeon`. What it says does not change from one floor to the next; its
 * end is told once.
 *
 * @since 1.8
 */
class Dungeon {
	/** Its name, as the game's map shows it. */
	public var name(default, null):String = "";

	/** How many floors it has, an infinite one included, where the game does not show it. */
	public var floorCount(default, null):Int;

	/** The game's map node constant. */
	public var map(default, null):String = "";

	/**
	 * Whether its results are in: from `Context.onDungeonEnd` until it is left. Still false for one the
	 * player leaves before.
	 * @since 1.9
	 */
	public var ended(default, null):Bool = false;

	/**
	 * Whether the results count it as a victory; false until `ended`.
	 * @since 1.9
	 */
	public var won(default, null):Bool = false;

	/** Read from its first floor: the server sends all of it with each one. */
	@:allow(mods.api._internal.Hub)
	function new(floor:DistributedDungeonFloor) {
		floorCount = (floor.getMaxFloorNum() : Int);
		var node = floor.gmMapNode;
		if (node == null || node.Constant == null)
			return;
		map = node.Constant;
		name = GameMasterLocale.getGameMasterSubString("DUNGEON_NAME", map);
	}

	@:allow(mods.api._internal.Hub)
	function end(won:Bool):Void {
		ended = true;
		this.won = won;
	}
}
