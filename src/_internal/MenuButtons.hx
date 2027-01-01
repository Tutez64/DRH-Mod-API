package mods.api._internal;

import brain.assetRepository.AssetLoadingComponent;
import brain.assetRepository.SwfAsset;
import brain.stateMachine.State;
import brain.uI.UIButton;
import brain.uI.UIObject;
import dBGlobals.DBGlobal;
import facade.DBFacade;
import haxe.Json;
import modding.ModContext;
import mods.api.MenuButton;
import mods.api.settings.Choice;
import mods.api.settings.Flag;
import mods.api.settings.Settings;
import openfl.Lib;
import openfl.display.MovieClip;
import openfl.display.Shape;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import openfl.text.TextFormat;
import stateMachine.mainStateMachine.RunState;
import stateMachine.mainStateMachine.TownState;
import sys.FileSystem;
import sys.io.File;
import town.HomeState;
import uI.hud.HudTopRightLayout;

/**
 * The mods' round buttons under the game's settings one: made of its art, listed under a button of
 * their own when there are several, and part of the town's navigation with the arrows or a controller.
 */
@:allow(mods.api)
class MenuButtons {
	static inline final TOWN_SWF = "Resources/Art2D/UI/db_UI_town.swf";

	static inline final BUTTON = "options_panel_button";

	/** The game's layer for its interface. */
	static inline final LAYER = 50;

	/** Over the end screen, which comes later in the same layer, and under the popups: the next one from the same corner. */
	static inline final END_LAYER = 53;

	/** The settings button's place and scale in town, and its scale in a dungeon. */
	static inline final TOWN_X = 1861.0;

	static inline final TOWN_Y = 150.0;

	static inline final TOWN_SCALE = 1.19;

	static inline final DUNGEON_SCALE = 0.9;

	/** From one button to the next, at scale 1, and half of a button's frame. */
	static inline final PITCH = 72.0;

	static inline final HALF = 33.0;

	/** Where the frame's centre is from the button's own origin, at scale 1. */
	static inline final CENTRE_X = 3.3;

	static inline final CENTRE_Y = -0.85;

	/** The scale of the listed buttons, against the list's own. */
	static inline final LISTED = 0.86;

	/** How low the list goes: with more buttons, they get smaller. */
	static inline final BOTTOM = 1050.0;

	/** How long the list stays open once the mouse left it, in milliseconds. */
	static inline final LINGER = 300;

	/** The pictures the list's button shows, at most, and their scale. */
	static inline final PICTURES = 4;

	static inline final PICTURE_SCALE = 0.5;

	static inline final EVERYWHERE = "everywhere";

	static inline final HIDDEN = "hidden";

	static inline final FILE = "menu.json";

	static var declared:Array<MenuButton> = [];

	static var settings:Null<Settings>;

	static var hover:Null<Flag>;

	static var facade:Null<DBFacade>;

	static var town:Null<SwfAsset>;

	static var titleFormat:Null<TextFormat>;

	static var embedded:Bool = false;

	/** Where the player is: `MenuButton.TOWN` or `MenuButton.DUNGEONS`, null elsewhere. */
	static var place:Null<String>;

	/** The town's main screen while the player is on it. */
	static var home:Null<HomeState>;

	/** The list as the player's clicks left it, in each place. */
	static var kept:Map<String, Bool> = [MenuButton.TOWN => true, MenuButton.DUNGEONS => false];

	/** Whether the dungeon's end screen shows. */
	static var atEnd:Bool = false;

	/** To be made again on the next frame: never from a button's own callback. */
	static var stale:Bool = false;

	static var root:Null<Sprite>;

	/** The list's own button, or the only one. */
	static var head:Null<UIButton>;

	/** The listed buttons and what is behind them. */
	static var list:Null<Sprite>;

	static var listed:Array<UIButton> = [];

	/** What each button is called and where its name goes. */
	static var labels:Array<{button:UIButton, name:String, right:Float, y:Float}> = [];

	static var arrow:Null<Shape>;

	/** The list and its button, where the mouse keeps it open. */
	static var area:Null<Rectangle>;

	/** Open for as long as the mouse or the arrows are on it. */
	static var passing:Bool = false;

	static var seenAt:Int = 0;

	/** The button of these the arrows or a controller are on. */
	static var focused:Null<UIObject>;

	static var over:Null<UIButton>;

	static var named:Null<UIButton>;

	static var label:Null<Sprite>;

	static function add(owner:ModContext, icon:Null<Sprite->Void>, places:Array<String>):MenuButton {
		for (button in declared)
			if (button.owner == owner)
				throw "menu button: the mod already has one";
		if (places == null || places.length == 0)
			throw "menu button: no places";
		for (place in places)
			if (place != MenuButton.TOWN && place != MenuButton.DUNGEONS)
				throw "menu button: no place called " + place;
		if (settings == null) {
			load();
			settings = @:privateAccess new Settings(Hub.core);
			hover = settings.flag("buttons_hover", "Buttons on hover",
				"Opens the mods' list under the mouse. A click keeps it open.", true);
			hover.onChange(function(_) changed());
		}
		var mod = Options.of(owner);
		var both = places.indexOf(MenuButton.TOWN) >= 0 && places.indexOf(MenuButton.DUNGEONS) >= 0;
		var choices:Array<Dynamic> = [];
		if (both)
			choices.push({value: EVERYWHERE, label: "Everywhere"});
		if (places.indexOf(MenuButton.TOWN) >= 0)
			choices.push({value: MenuButton.TOWN, label: "Town"});
		if (places.indexOf(MenuButton.DUNGEONS) >= 0)
			choices.push({value: MenuButton.DUNGEONS, label: "Dungeons"});
		choices.push({value: HIDDEN, label: "Hidden"});
		var choice = settings.choice("button." + mod.id, mod.name, "", choices, choices[0].value);
		choice.onChange(function(_) changed());
		var button = new MenuButton(owner, mod.name, "button:" + mod.id, choice);
		declared.push(button);
		button.icon = icon;
		start();
		return button;
	}

	static function changed():Void {
		stale = true;
	}

	static function ready():Void {
		facade = Hub.facade();
		start();
	}

	/** Once the game exists and a mod has a button. */
	static function start():Void {
		if (facade == null || declared.length == 0 || Hub.core.overlay.hasEventListener(Event.ENTER_FRAME))
			return;
		Hub.core.overlay.addEventListener(Event.ENTER_FRAME, frame);
		new AssetLoadingComponent(facade).getSwfAsset(DBFacade.buildFullDownloadPath(TOWN_SWF), function(asset:SwfAsset) {
			town = asset;
			var popup:MovieClip = cast town.instantiateRuntimeSymbol("popup", []);
			var title:Null<TextField> = popup == null ? null : cast popup.getChildByName("title_label");
			if (title != null) {
				titleFormat = new TextFormat(title.defaultTextFormat.font, 20, 0xFFFFFF);
				embedded = title.embedFonts;
			}
			changed();
		});
	}

	static function stateEnter(state:State):Void {
		if (Std.isOfType(state, HomeState))
			moved(MenuButton.TOWN, cast state);
		// A party's run starts from the main screen without its exit.
		else if (Std.isOfType(state, RunState))
			moved(MenuButton.DUNGEONS, null);
	}

	static function stateExit(state:State):Void {
		// Up to DRH 21, the main screen's own exit is not told when the town is left from it.
		if (Std.isOfType(state, HomeState) || Std.isOfType(state, TownState) || Std.isOfType(state, RunState))
			moved(null, null);
	}

	/** The dungeon's end screen is about to cover them. */
	static function dungeonEnded():Void {
		atEnd = true;
		changed();
	}

	static function moved(to:Null<String>, screen:Null<HomeState>):Void {
		clear();
		atEnd = false;
		place = to;
		home = screen;
		passing = false;
		changed();
	}

	static function frame(_:Event):Void {
		if (stale) {
			stale = false;
			try {
				build();
			} catch (e:Dynamic) {
				clear();
				Hub.log("menu buttons: " + Std.string(e));
			}
		}
		if (root == null)
			return;
		follow();
		name();
	}

	/** The buttons to show here, in load order. */
	static function shown():Array<MenuButton> {
		var here = [
			for (button in declared)
				if (button.icon != null && button.visible && button.owner.alive
					&& (button.place.value == EVERYWHERE || button.place.value == place))
					button
		];
		var order = Hub.order;
		here.sort(function(a, b) {
			var by = order.indexOf(a.owner) - order.indexOf(b.owner);
			return by != 0 ? by : declared.indexOf(a) - declared.indexOf(b);
		});
		return here;
	}

	static function build():Void {
		var wasFocused = focused == null ? -1 : listed.indexOf(cast focused);
		var hadFocus = focused != null;
		clear();
		if (place == null || town == null)
			return;
		var buttons = shown();
		if (buttons.length == 0)
			return;
		var inTown = place == MenuButton.TOWN;
		var gear = inTown ? null : HudTopRightLayout.gearPosition();
		var scale = inTown ? TOWN_SCALE : DUNGEON_SCALE;
		// The centre of the first frame, right under the settings button's
		var x:Float = (inTown ? TOWN_X : gear.x) + CENTRE_X * scale;
		var y:Float = (inTown ? TOWN_Y : gear.y) + (CENTRE_Y + PITCH) * scale;
		root = new Sprite();
		if (buttons.length == 1) {
			head = make(root, buttons[0].name, x, y, scale, press(buttons[0]), picture(buttons[0]));
		} else {
			var half = HALF * scale;
			var top = y + half + 12 * scale;
			var small = Math.min(LISTED, (BOTTOM - top) / (PITCH * scale * buttons.length));
			var pitch = PITCH * scale * small;
			var bottom = top + pitch * buttons.length;
			area = new Rectangle(x - half, y - half, half * 2, bottom - y + half);
			list = new Sprite();
			var back = new Shape();
			back.graphics.beginFill(0x120A04, 0.5);
			back.graphics.drawRoundRect(x - half, y + half + 2, half * 2, bottom - y - half - 2, 16 * scale, 16 * scale);
			back.graphics.endFill();
			list.addChild(back);
			root.addChild(list);
			for (i in 0...buttons.length)
				listed.push(make(list, buttons[i].name, x, top + pitch * (i + 0.5), scale * small, press(buttons[i]), picture(buttons[i])));
			head = make(root, "Mods", x, y, scale, toggle, pictures(buttons));
			arrow = triangle();
			arrow.x = x;
			arrow.y = y + half + 3;
			root.addChild(arrow);
		}
		facade.sceneGraphManager.addChild(root, atEnd ? END_LAYER : LAYER);
		show();
		if (hadFocus && home != null)
			focus(wasFocused >= 0 && wasFocused < listed.length && opened() ? listed[wasFocused] : head);
	}

	static function clear():Void {
		unlink();
		for (button in listed)
			button.destroy();
		listed = [];
		if (head != null)
			head.destroy();
		if (root != null && facade != null)
			facade.sceneGraphManager.removeChild(root);
		labels = [];
		root = list = label = null;
		arrow = null;
		area = null;
		head = over = named = null;
		focused = null;
	}

	/** A button whose frame is centred on `x` and `y`. */
	static function make(into:Sprite, name:String, x:Float, y:Float, scale:Float, press:Void->Void, draw:Sprite->Void):UIButton {
		var clip:MovieClip = cast town.instantiateRuntimeSymbol(BUTTON, []);
		var up:MovieClip = cast clip.getChildByName("up");
		// The gear is drawn last, over the frame.
		up.getChildAt(up.numChildren - 1).visible = false;
		var icon = new Sprite();
		draw(icon);
		up.addChild(icon);
		clip.x = x - CENTRE_X * scale;
		clip.y = y - CENTRE_Y * scale;
		clip.scaleX = clip.scaleY = scale;
		into.addChild(clip);
		var button = new UIButton(facade, clip);
		button.rolloverFilter = DBGlobal.UI_ROLLOVER_FILTER;
		button.releaseCallback = press;
		button.rollOverCallback = function() {
			over = button;
			if (button == head && hover.value && list != null)
				pass(true);
		};
		button.rollOutCallback = function() {
			if (over == button)
				over = null;
		};
		labels.push({button: button, name: name, right: x - (HALF + 9) * scale, y: y});
		return button;
	}

	static function press(button:MenuButton):Void->Void {
		return function() Hub.emit(button.event, null);
	}

	/** The mod's icon, left out when it throws. */
	static function picture(button:MenuButton):Sprite->Void {
		return function(into:Sprite) {
			try {
				button.icon(into);
			} catch (e:Dynamic) {
				button.owner.log("menu button: icon: " + Std.string(e));
			}
		};
	}

	/** The first icons, small: two side by side, a third centred under them, or two rows. */
	static function pictures(buttons:Array<MenuButton>):Sprite->Void {
		return function(into:Sprite) {
			var count = buttons.length < PICTURES ? buttons.length : PICTURES;
			for (i in 0...count) {
				var small = new Sprite();
				small.x = count == 3 && i == 2 ? 0 : (i % 2 == 0 ? -12 : 12);
				small.y = count == 2 ? 0 : (i < 2 ? -11 : 11);
				small.scaleX = small.scaleY = PICTURE_SCALE;
				picture(buttons[i])(small);
				into.addChild(small);
			}
		};
	}

	static function triangle():Shape {
		var shape = new Shape();
		var g = shape.graphics;
		g.lineStyle(2, 0x1E1006);
		g.beginFill(0xFFE27A);
		g.moveTo(-8, -5);
		g.lineTo(8, -5);
		g.lineTo(0, 6);
		g.lineTo(-8, -5);
		g.endFill();
		return shape;
	}

	static function opened():Bool {
		return list != null && (kept.get(place) || passing);
	}

	/** The list as it is now, open or closed. */
	static function show():Void {
		if (list != null) {
			list.visible = opened();
			arrow.scaleY = opened() ? -1 : 1;
			if (!opened() && over != null && over != head)
				over = null;
		}
		link();
	}

	static function pass(on:Bool):Void {
		seenAt = Lib.getTimer();
		if (passing == on)
			return;
		var was = opened();
		passing = on;
		if (opened() != was)
			show();
	}

	/** A click on the list's button keeps the list open, or closes it. */
	static function toggle():Void {
		kept.set(place, !kept.get(place));
		passing = false;
		save();
		show();
	}

	/** Keeps the list open while the mouse or the arrows are on it, and closes it after them. */
	static function follow():Void {
		var inside = area != null && area.contains(root.mouseX, root.mouseY);
		var at:Null<UIObject> = home == null ? null : facade.menuNavigationController.focusedUiObject;
		if (at != head && listed.indexOf(cast at) < 0)
			at = null;
		// The mouse gives the focus too, and leaves it behind: it only counts when it comes from elsewhere.
		var came = at != focused && !inside && over == null;
		if (at == null || inside || over != null)
			arrowed = false;
		else if (came)
			arrowed = true;
		focused = at;
		if (list == null || !hover.value)
			return;
		if (arrowed && came && at == head)
			pass(true);
		else if (inside || over != null || arrowed)
			seenAt = Lib.getTimer();
		else if (passing && Lib.getTimer() - seenAt > LINGER)
			pass(false);
	}

	/** Whether the focus on one of these came from the arrows or a controller. */
	static var arrowed:Bool = false;

	/** The name of the button the mouse or the arrows are on, at its left. */
	static function name():Void {
		var at = over != null ? over : (arrowed ? cast focused : null);
		if (at == named)
			return;
		named = at;
		if (label != null)
			root.removeChild(label);
		label = null;
		for (entry in labels)
			if (entry.button == at && titleFormat != null) {
				label = tag(entry.name, entry.right, entry.y);
				root.addChild(label);
			}
	}

	static function tag(name:String, right:Float, y:Float):Sprite {
		var tag = new Sprite();
		tag.mouseEnabled = tag.mouseChildren = false;
		var field = new TextField();
		field.selectable = false;
		field.embedFonts = embedded;
		field.defaultTextFormat = titleFormat;
		field.text = name.toUpperCase();
		field.width = field.textWidth + 8;
		field.height = field.textHeight + 6;
		var width = field.width + 16;
		var back = new Shape();
		back.graphics.lineStyle(2, 0x1E140F);
		back.graphics.beginFill(0x3A2B24, 0.95);
		back.graphics.drawRoundRect(right - width, y - 17, width, 34, 10, 10);
		back.graphics.endFill();
		field.x = right - width + 8;
		field.y = y - field.textHeight / 2 - 2;
		tag.addChild(back);
		tag.addChild(field);
		return tag;
	}

	/** In town, the arrows go from the settings button through these, then to the one it led to. */
	static function link():Void {
		if (home == null || head == null)
			return;
		var above:UIButton = @:privateAccess home.mOptionsButton;
		var below:UIButton = @:privateAccess home.mCreditsButton;
		var left:UIButton = @:privateAccess home.mInventoryButton;
		if (above == null || above.root == null || below == null || below.root == null)
			return;
		var open = opened();
		if (!open && listed.indexOf(cast facade.menuNavigationController.focusedUiObject) >= 0)
			focus(head);
		var chain = open ? [head].concat(listed) : [head];
		for (button in [head].concat(listed)) {
			button.clearUpNavigation();
			button.clearDownNavigation();
			button.clearLeftNavigation();
		}
		above.clearDownNavigation();
		above.downNavigation = head;
		for (i in 0...chain.length) {
			chain[i].upNavigation = i == 0 ? above : chain[i - 1];
			chain[i].downNavigation = i == chain.length - 1 ? below : chain[i + 1];
			if (left != null && left.root != null)
				chain[i].leftNavigation = left;
		}
	}

	/** Moves the focus from here, which `follow` does not take for the arrows. */
	static function focus(button:UIButton):Void {
		facade.menuNavigationController.setFocusedUiObject(button);
		focused = button;
	}

	/** Gives the town's navigation back as the game made it. */
	static function unlink():Void {
		if (home == null || head == null)
			return;
		var above:UIButton = @:privateAccess home.mOptionsButton;
		var below:UIButton = @:privateAccess home.mCreditsButton;
		if (above == null || above.root == null)
			return;
		above.clearDownNavigation();
		if (below != null && below.root != null)
			above.downNavigation = below;
		var at = facade.menuNavigationController.focusedUiObject;
		if (at != null && (at == head || listed.indexOf(cast at) >= 0))
			facade.menuNavigationController.setFocusedUiObject(above);
	}

	static function load():Void {
		try {
			var path = Hub.core.data + "/" + FILE;
			if (!FileSystem.exists(path))
				return;
			var held:Dynamic = Json.parse(File.getContent(path));
			for (where in [MenuButton.TOWN, MenuButton.DUNGEONS]) {
				var open:Dynamic = Reflect.field(held, where);
				if (Std.isOfType(open, Bool))
					kept.set(where, open);
			}
		} catch (e:Dynamic) {
			Hub.log("menu buttons: could not read " + FILE + ": " + Std.string(e));
		}
	}

	static function save():Void {
		try {
			var held:Dynamic = {};
			for (where in [MenuButton.TOWN, MenuButton.DUNGEONS])
				Reflect.setField(held, where, kept.get(where));
			File.saveContent(Hub.core.data + "/" + FILE, Json.stringify(held));
		} catch (e:Dynamic) {
			Hub.log("menu buttons: could not write " + FILE + ": " + Std.string(e));
		}
	}
}
