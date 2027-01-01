package mods.api.dungeon;

/**
 * A line a player wrote in the dungeon's chat, told by `Context.onChat`. It stays as it was received.
 *
 * @since 1.9
 */
class ChatMessage {
	/** Who wrote it: their account and their screen name. */
	public var accountId(default, null):UInt;
	public var name(default, null):String;

	/** True for the local player's own. */
	public var local(default, null):Bool;

	/** What they wrote, without their name, as the server sent it. */
	public var text(default, null):String;

	/** Its player, null for one whose hero has not been met yet. */
	public var player(default, null):Null<Player>;

	@:allow(mods.api._internal.Hub)
	function new(accountId:UInt, name:String, local:Bool, line:String, player:Null<Player>) {
		this.accountId = accountId;
		this.name = name;
		this.local = local;
		this.player = player;
		// The game sends the line as its chat shows it.
		var prefix = name + ": ";
		text = StringTools.startsWith(line, prefix) ? line.substr(prefix.length) : line;
	}
}
