package mods.api;

import modding.ModContext;
import mods.api._internal.Hub;
import mods.api._internal.MenuButtons;
import mods.api.settings.Choice;
import openfl.display.Sprite;

/**
 * A mod's round button under the game's settings one, added with `Context.menuButton`.
 *
 * With two mods' or more, a button opens and closes their list: the player's click keeps it open, and
 * the mouse over it opens it. Alone, it shows by itself. They are in load order. The player chooses in
 * the settings, in the `api`'s own section, where each one shows.
 *
 * @since 1.8
 */
class MenuButton {
	/** On the town's main screen. */
	public static inline final TOWN = "town";

	/** During a run, its end screen included. */
	public static inline final DUNGEONS = "dungeons";

	/**
	 * Draws the icon into the sprite it is given, centred on its origin, in about 40 by 40. Called for
	 * each picture of it, the small one on the list's button included, and again whenever they are made
	 * anew. While null, the button does not show: set it once the mod has its art.
	 */
	public var icon(default, set):Null<Sprite->Void>;

	/** Whether the mod shows it, true at first. Hidden, it leaves no gap. */
	public var visible(default, set):Bool = true;

	@:allow(mods.api._internal)
	var owner:ModContext;

	/** The mod's. */
	@:allow(mods.api._internal)
	var name:String;

	/** The name its handlers listen under. */
	@:allow(mods.api._internal)
	var event:String;

	/** Where the player wants it. */
	@:allow(mods.api._internal)
	var place:Choice;

	@:allow(mods.api._internal)
	function new(owner:ModContext, name:String, event:String, place:Choice) {
		this.owner = owner;
		this.name = name;
		this.event = event;
		this.place = place;
	}

	function set_icon(value:Null<Sprite->Void>):Null<Sprite->Void> {
		icon = value;
		MenuButtons.changed();
		return value;
	}

	function set_visible(value:Bool):Bool {
		if (visible != value) {
			visible = value;
			MenuButtons.changed();
		}
		return value;
	}

	/** The button is pressed: with the mouse, or in town with the arrows or a controller too. */
	public function onPress(handler:Void->Void):Subscription {
		return Hub.listen(owner, event, handler == null ? null : function(_:Dynamic) handler());
	}
}
