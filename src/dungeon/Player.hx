package mods.api.dungeon;

import brain.jsonRPC.JSONRPCService;
import distributedObjects.PresenceManager;
import events.FriendSummaryNewsFeedEvent;
import facade.DBFacade;
import facade.Locale;
import flash.display.Sprite;
import flash.text.TextFormat;
import mods.api._internal.Art;
import mods.api._internal.Hub;
import uI.friendManager.UIFriendManager;
import uI.popup.DBUITwoButtonPopup;
import uI.popup.UIReportPopup;

/**
 * A player met in the dungeon in progress, the local one included, kept once they have left: `hero` is
 * then null, and the rest holds what was last read from their hero.
 *
 * `addFriend`, `block` and `report` return false when there is nobody to act on (the local player).
 * `sent` runs once the server accepted, never on cancel or error.
 *
 * @since 1.0
 */
class Player {
	public var accountId(default, null):UInt;

	/** True for the local player. */
	public var local(default, null):Bool;

	/** Screen name. */
	public var name(get, never):String;

	/** Its hero on the current floor; null between floors and once the player has left. */
	public var hero(default, null):Null<Hero>;

	/**
	 * Whether they left the dungeon, as the end screen knows it. False while `hero` is null because they
	 * finished the floor before the others or are still loading the next one. A lost connection shows once
	 * the server gives up on it. Always false for the local player, whose own leaving changes nobody's.
	 * @since 1.9
	 */
	@:allow(mods.api._internal.Hub)
	public var left(default, null):Bool = false;

	/** Whether the local account has this player as a friend. */
	public var isFriend(get, never):Bool;

	/** Last values read from the player's hero, for the portrait, the star and the report. */
	var knownName:String = "";

	var knownClass:UInt = 0;

	var knownExperience:UInt = 0;

	var knownSkin:UInt = 0;

	var knownAscension:UInt = 0;

	@:allow(mods.api._internal.Hub)
	function new(accountId:UInt, local:Bool) {
		this.accountId = accountId;
		this.local = local;
	}

	@:allow(mods.api._internal.Hub)
	@:allow(mods.api.dungeon.Hero)
	function setHero(value:Null<Hero>):Void {
		remember();
		hero = value;
		remember();
	}

	/** Reads the current hero, if it is still there. */
	function remember():Void {
		var live = hero == null ? null : @:privateAccess hero.live();
		if (live == null)
			return;
		var value = live.screenName;
		if (value != null)
			knownName = value;
		knownClass = live.type;
		knownExperience = live.experiencePoints;
		knownSkin = live.skinType;
		knownAscension = live.ascensionLevel;
	}

	function get_name():String {
		remember();
		return knownName;
	}

	function get_isFriend():Bool {
		var facade = Hub.facade();
		return facade != null && facade.dbAccountInfo != null && facade.dbAccountInfo.isFriend(accountId);
	}

	/** The player's picture, as on the end screen: the icon of their hero's skin, centred in a `size` square. */
	public function createPortrait(size:Float):Sprite {
		remember();
		return Art.skinPortrait(knownSkin, size);
	}

	/**
	 * The ascension star of their hero with its number, as the game shows it by a portrait, centred in a
	 * `size` square. Empty for a hero that never ascended.
	 * @since 1.4
	 */
	public function createAscensionStar(size:Float):Sprite {
		remember();
		return Art.ascensionStar(knownAscension, size);
	}

	/** Sends a friend request, as the end screen does. */
	public function addFriend(?sent:Void->Void):Bool {
		var facade = actor();
		if (facade == null)
			return false;
		var info = facade.dbAccountInfo;
		var rpc = JSONRPCService.getFunction("DRFriendRequest", facade.rpcRoot + "friendrequests");
		var onError = UIFriendManager.createFriendRPCErrorCallback(facade, "api addFriend");
		// no Facebook id since 1.0: null, as the end screen sends
		rpc(info.name, info.trophies, info.activeAvatarSkinId, null, info.id, accountId, facade.demographics, facade.validationToken,
			function(result:Dynamic) {
				if (!answered(result))
					return;
				// As the end screen: [friends, request] once the other side had already asked.
				if (Std.isOfType(result, Array)) {
					var list:Array<Dynamic> = result;
					// `new Vector` has no runtime class to build from a script: its UInt form is openfl's IntVector.
					var ids:Dynamic = Type.createInstance(Type.resolveClass("openfl._Vector.IntVector"), [0, false, null]);
					ids.push(ASCompat.asUint(Reflect.field(list[1], "account_id")));
					PresenceManager.instance().addFriends(ids);
					facade.dbAccountInfo.addFriendCallback(list[0]);
				}
				Hub.safely(sent);
			}, onError);
		return true;
	}

	/** Asks for confirmation with the game's popup, then blocks the player. */
	public function block(?sent:Void->Void):Bool {
		var facade = actor();
		if (facade == null)
			return false;
		var person = name;
		// The layer name, new in 1.0, registers the popup with the controller navigation.
		var popup = new DBUITwoButtonPopup(facade, "API_BLOCK_PLAYER_POPUP", Locale.getString("BLOCK") + " " + person + "?",
			person + Locale.getString("VICTORY_SCREEN_BLOCK_POPUP_MESSAGE"), Locale.getString("BLOCK"), function() {
				var rpc = JSONRPCService.getFunction("IgnoreFriend", facade.rpcRoot + "friendrequests");
				rpc(facade.dbAccountInfo.id, accountId, facade.validationToken, function(result:Dynamic) {
					if (answered(result))
						Hub.safely(sent);
				});
			}, Locale.getString("CANCEL"), null);
		var format = new TextFormat();
		format.color = FriendSummaryNewsFeedEvent.FRIEND_NAME_HIGHLIGHT_COLOR;
		popup.colorizeMessage(format, 0, person.length);
		return true;
	}

	/**
	 * Opens the game's report popup. The match lists the players with a hero on the floor, plus this one
	 * if they have left, close to the end screen's four slots.
	 */
	public function report(?sent:Void->Void):Bool {
		var facade = actor();
		if (facade == null)
			return false;
		var match:Array<Dynamic> = [];
		var listed = false;
		for (other in Hub.state.players) {
			if (other.hero == null && other != this)
				continue;
			other.remember();
			if (other == this)
				listed = true;
			match.push({"accountId": other.accountId, "heroType": other.knownClass, "xp": other.knownExperience});
		}
		if (!listed)
			match.push({"accountId": accountId, "heroType": knownClass, "xp": knownExperience});
		new UIReportPopup(facade, name, accountId, cast match, function() {}, function(result:Dynamic) {
			if (answered(result))
				Hub.safely(sent);
		});
		return true;
	}

	/**
	 * The end screen's test for a successful answer, kept as written: an object answer has no length,
	 * reads NaN, and passes.
	 */
	static function answered(result:Dynamic):Bool {
		return result != null && !(ASCompat.toNumberField(result, "length") <= 0);
	}

	/** The facade when there is someone else to act on, null otherwise. */
	function actor():Null<DBFacade> {
		var facade = Hub.facade();
		if (local || facade == null || facade.dbAccountInfo == null || accountId == facade.dbAccountInfo.id)
			return null;
		return facade;
	}
}
