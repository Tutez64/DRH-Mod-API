package mods.api._internal;

import haxe.Timer;
import input.keyBindings.KeyNames;
import modding.ModContext;
import mods.api.Dictionaries;
import openfl.Vector;
import openfl.events.Event;
import openfl.events.KeyboardEvent;
import settings.model.KeyBindingValue;
import settings.model.SettingBuilder;
import settings.model.SettingDefinition;
import settings.model.SettingsModel;

/**
 * Every mod's options and key actions, shown in the game's own settings menu. Not for mods: they go
 * through `Context.settings` and `Context.keys`.
 *
 * Each entry becomes a definition of the game's settings catalog, with the game's own row: key actions
 * at the end of CONTROLS, options in a tab, a mod's together under a header. The game then does the
 * rest: its menu, its reset, and its rule that a key is one action's, the game's own included. That rule
 * knows no modifiers: `holder` and `changed` let the mods' actions share a key when theirs differ. A value
 * is the mod's all along, kept in its data folder; the game reads and writes it through the entry's
 * binding.
 *
 * A game that opens its settings to mods (`modding.ModSettings`, from DRH 18) takes the definitions
 * itself: it gives the options a MODS tab, draws the headers, makes a button's row and keeps the values
 * out of its own file. Before it, they are put in the catalog from here, the options in ADVANCED, and
 * `OptionsMenu` draws the headers.
 */
@:allow(mods.api)
class Options {
	/** Where the options go in a game that has no tab for the mods. */
	static inline final OPTIONS_CATEGORY = "advanced";

	/** The game's own way in, null before DRH 18. Reached by name: a mod naming it would not load without it. */
	static var host:Dynamic = findHost();

	static inline final KEYS_CATEGORY = "controls";

	/** The game's settings menu and its reset confirmation, where a key pressed is one being picked. */
	static inline final MENU_LAYER = "SETTINGS_MENU";

	static inline final RESET_LAYER = "SETTINGS_RESET_CONFIRM_POPUP";

	/** In the order the mods declared first, which is their load order. */
	static var mods:Array<ModOptions> = [];

	/** The game's settings, null before `ready`. */
	static var model:Null<SettingsModel>;

	static var keysHooked:Bool = false;

	static var shiftDown:Bool = false;

	static var ctrlDown:Bool = false;

	static var altDown:Bool = false;

	/** The keys held now, by key code. */
	static var held:Map<Int, Bool> = new Map();

	/** The keys the menu has just taken from entries, until it gives them to the action they were picked for. */
	static var taken:Array<{entry:Entry, slot:String, key:Int}> = [];

	static function findHost():Dynamic {
		var type:Dynamic = Type.resolveClass("modding.ModSettings");
		return type != null && Reflect.field(type, "add") != null && Reflect.field(type, "button") != null ? type : null;
	}

	static function hostCall(name:String, arguments:Array<Dynamic>):Dynamic {
		return Reflect.callMethod(host, Reflect.field(host, name), arguments);
	}

	/** The tab the game gives the mods' options. */
	static function hostCategory():String {
		var category:Dynamic = Reflect.field(host, "CATEGORY");
		return Std.isOfType(category, String) ? category : "mods";
	}

	/** Whether the game shows a button's row. */
	static function buttons():Bool {
		return host != null;
	}

	static function of(core:ModContext):ModOptions {
		for (mod in mods)
			if (mod.core == core)
				return mod;
		var mod = new ModOptions(core);
		mods.push(mod);
		return mod;
	}

	/** A declared entry is in: in the menu at once when the game has its settings, at `ready` otherwise. */
	static function declared(entry:Entry):Void {
		if (entry.kind == Entry.KEY && !keysHooked && Hub.core != null) {
			keysHooked = true;
			Hub.core.onKeyDown(keyDown);
		}
		if (model != null)
			show(entry);
	}

	/** The game exists: its settings take every entry declared so far, and the keyboard is watched. */
	static function ready():Void {
		var facade = Hub.facade();
		if (facade == null)
			return;
		try {
			model = facade.settingsModel;
			for (mod in mods)
				for (entry in mod.entries)
					show(entry);
			model.addChangeListener(changed);
		} catch (e:Dynamic) {
			model = null;
			Hub.log("settings: the game's menu does not take the mods' options: " + Std.string(e));
		}
		// Before the core's own listener (1000), which calls `keyDown`.
		facade.stageRef.addEventListener(KeyboardEvent.KEY_DOWN, stageKeyDown, false, 1001);
		facade.stageRef.addEventListener(KeyboardEvent.KEY_UP, stageKeyUp, false, 1001);
		facade.stageRef.addEventListener(Event.DEACTIVATE, deactivated);
		if (host == null)
			OptionsMenu.start();
	}

	static function stageKeyDown(event:KeyboardEvent):Void {
		modifiers(event);
		held.set(event.keyCode, true);
	}

	static function stageKeyUp(event:KeyboardEvent):Void {
		modifiers(event);
		held.remove(event.keyCode);
	}

	static function modifiers(event:KeyboardEvent):Void {
		shiftDown = event.shiftKey;
		ctrlDown = event.ctrlKey;
		altDown = event.altKey;
	}

	static function deactivated(event:Event):Void {
		shiftDown = ctrlDown = altDown = false;
		held = new Map();
	}

	/** The entry's definition, placed in the game's catalog after its mod's others of the same tab. */
	static function show(entry:Entry):Void {
		if (model == null || entry.definition != null || !entry.owner.core.alive)
			return;
		if (entry.kind == Entry.BUTTON) {
			if (host == null)
				return;
			var press = function() pressed(entry);
			// A game before DRH 20 has no description for a button
			entry.definition = Reflect.field(host, "action") != null ? hostCall("action", [
				entry.gameId(),
				entry.owner.name,
				entry.label.toUpperCase(),
				entry.description,
				entry.caption.toUpperCase(),
				press
			]) : hostCall("button", [entry.gameId(), entry.owner.name, entry.label.toUpperCase(), entry.caption.toUpperCase(), press]);
			return;
		}
		var isKey = entry.kind == Entry.KEY;
		var category:String = isKey ? KEYS_CATEGORY : (host != null ? hostCategory() : OPTIONS_CATEGORY);
		var builder = new SettingBuilder(entry.gameId(), category).literalText(title(entry, host == null && OptionsMenu.failed), entry.description)
			.boundTo(new EntryBinding(entry));
		if (isKey) {
			unbindTaken(entry);
			// A key left to its holder is not this action's default either: the row's own reset would
			// take it back from the holder, one of the game's keys for instance.
			builder.defaultsTo(KeyBindingValue.make(entry.yielded == entry.defaultKey ? 0 : entry.defaultKey, 0)).keyBinding(entry.gameId());
		} else if (entry.kind == Entry.CHOICE) {
			// The game shows a choice's value itself when it has no text key: the label is that value.
			builder.defaultsTo(entry.labelOf(entry.defaultValue));
			for (label in entry.labels)
				builder.choice(label, "");
		} else if (entry.kind == Entry.SLIDER) {
			builder.defaultsTo(entry.defaultValue).range(entry.minimum, entry.maximum, entry.step).displayedAs(1, entry.decimals);
		} else {
			builder.defaultsTo(entry.defaultValue == true);
		}
		var definition = builder.build();
		if (definition.choices != null)
			for (i in 0...definition.choices.length)
				definition.choices[i].labelKey = null;

		if (host != null) {
			hostCall("add", [definition, entry.owner.name]);
			entry.definition = definition;
			return;
		}
		var catalog = model.catalog;
		var definitions:Vector<SettingDefinition> = @:privateAccess catalog.mDefinitions;
		var prefix = "mods." + entry.owner.id + ".";
		var after = -1;
		for (i in 0...definitions.length)
			if (definitions[i].category == definition.category && StringTools.startsWith(definitions[i].id, prefix))
				after = i;
		if (after < 0 || after == definitions.length - 1)
			definitions.push(definition);
		else
			definitions.insertAt(after + 1, definition);
		Dictionaries.set(@:privateAccess catalog.mDefinitionsById, definition.id, definition);
		entry.definition = definition;
		var value:Dynamic = modelValue(entry);
		Reflect.setField(@:privateAccess model.mValues, definition.id, value);
		Reflect.setField(@:privateAccess model.mLoadedValues, definition.id, value);
	}

	/** What an entry's row is called: its label, after its mod's name when the menu shows no header for it. */
	static function title(entry:Entry, named:Bool):String {
		var title = ((named ? entry.owner.name + ": " : "") + entry.label).toUpperCase();
		if (entry.kind == Entry.KEY && (entry.shift || entry.ctrl || entry.alt))
			title += " (" + modifiersLabel(entry) + ")";
		return title;
	}

	/** Without headers, each row says whose it is. */
	static function nameRows():Void {
		for (mod in mods)
			for (entry in mod.entries)
				if (entry.definition != null)
					entry.definition.labelText = title(entry, true);
	}

	/** The entry a definition of the game's catalog stands for, null for one of the game's own. */
	static function entryOf(definition:Null<SettingDefinition>):Null<Entry> {
		if (definition == null)
			return null;
		for (mod in mods)
			for (entry in mod.entries)
				if (entry.definition == definition)
					return entry;
		return null;
	}

	/** Takes a mod's entries out of the menu, once it failed. */
	static function hideFailed():Void {
		if (model == null)
			return;
		for (mod in mods) {
			if (mod.core.alive)
				continue;
			for (entry in mod.entries)
				hide(entry);
		}
	}

	static function hide(entry:Entry):Void {
		var definition = entry.definition;
		if (definition == null || model == null)
			return;
		entry.definition = null;
		if (host != null) {
			hostCall("remove", [definition]);
			return;
		}
		var catalog = model.catalog;
		var definitions:Vector<SettingDefinition> = @:privateAccess catalog.mDefinitions;
		var at = definitions.indexOf(definition);
		if (at >= 0)
			definitions.splice(at, 1);
		Dictionaries.remove(@:privateAccess catalog.mDefinitionsById, definition.id);
	}

	/** A key another action holds, the game's or a mod's shown before, is not this entry's as well. */
	static function unbindTaken(entry:Entry):Void {
		if (entry.key != 0 && holder(entry.key, entry) != null) {
			entry.owner.core.log("key " + modifiersLabel(entry) + KeyNames.displayName(entry.key) + " of " + entry.id + " is taken: left unassigned");
			entry.yielded = entry.key;
			entry.key = 0;
		}
		if (entry.alternate != 0 && holder(entry.alternate, entry) != null)
			entry.alternate = 0;
	}

	/**
	 * The id of the key action, in the game's settings, that keeps the key from this entry: one of the
	 * game's, which looks at no modifier, or a mod's with the same modifiers.
	 */
	static function holder(key:Int, entry:Entry):Null<String> {
		var definitions:Vector<SettingDefinition> = model.catalog.definitions;
		for (i in 0...definitions.length) {
			var definition = definitions[i];
			if (definition == entry.definition || !definition.isKeyBinding || !holds(definition, key))
				continue;
			var other = entryOf(definition);
			if (other == null || other.sameModifiers(entry))
				return definition.id;
		}
		return null;
	}

	static function holds(definition:SettingDefinition, key:Int):Bool {
		var value:Dynamic = model.getValue(definition.id);
		return value != null && (KeyBindingValue.primary(value) == key || KeyBindingValue.alternate(value) == key);
	}

	/**
	 * A setting changed. Picking a key in the menu takes it from every action first, whatever their
	 * modifiers: when it was picked for a mod's action, those with other modifiers have it back.
	 */
	static function changed(id:String):Void {
		if (taken.length == 0)
			return;
		var definition = model.catalog.getDefinition(id);
		if (definition == null || !definition.isKeyBinding)
			return;
		var picked = [for (loss in taken) if (holds(definition, loss.key)) loss];
		if (picked.length == 0)
			return;
		taken = [];
		var taker = entryOf(definition);
		if (taker == null)
			return;
		for (loss in picked) {
			var entry = loss.entry;
			if (entry.definition != null && !entry.sameModifiers(taker))
				model.setValue(entry.definition.id, KeyBindingValue.withSlot(modelValue(entry), loss.slot, loss.key));
		}
	}

	/** The menu emptied a slot of the entry: remembered for `changed`, which comes in the same go or not at all. */
	static function lose(entry:Entry, slot:String, key:Int):Void {
		if (taken.length == 0)
			Timer.delay(function() taken = [], 0);
		taken.push({entry: entry, slot: slot, key: key});
	}

	/** An entry's value as the game's settings hold it. */
	static function modelValue(entry:Entry):Dynamic {
		if (entry.kind == Entry.KEY)
			return KeyBindingValue.make(entry.key, entry.alternate);
		if (entry.kind == Entry.CHOICE)
			return entry.labelOf(entry.value);
		return entry.value;
	}

	/** The game's settings gave an entry a value: the player in the menu, its reset, or `set`. */
	static function fromModel(entry:Entry, value:Dynamic):Void {
		if (entry.kind == Entry.KEY) {
			var key = KeyBindingValue.primary(value);
			var alternate = KeyBindingValue.alternate(value);
			// Assigning a key in the menu takes it from its holder first. A key someone still holds was
			// given another way, the reset to every default: it stays the holder's.
			if (model != null && entry.definition != null) {
				var freed = value;
				var left = 0;
				if (key != 0 && holder(key, entry) != null) {
					freed = KeyBindingValue.withSlot(freed, KeyBindingValue.PRIMARY, 0);
					left = key;
				}
				if (alternate != 0 && holder(alternate, entry) != null)
					freed = KeyBindingValue.withSlot(freed, KeyBindingValue.ALTERNATE, 0);
				if (!KeyBindingValue.equals(freed, value)) {
					model.setValue(entry.definition.id, freed);
					if (left != 0 && entry.key == 0) {
						entry.yielded = left;
						entry.owner.save();
					}
					return;
				}
				if (key == 0 && entry.key != 0)
					lose(entry, KeyBindingValue.PRIMARY, entry.key);
				if (alternate == 0 && entry.alternate != 0)
					lose(entry, KeyBindingValue.ALTERNATE, entry.alternate);
			}
			if (key == entry.key && alternate == entry.alternate)
				return;
			entry.key = key;
			entry.alternate = alternate;
			entry.yielded = 0;
			entry.owner.save();
			return;
		}
		var changed:Dynamic = value;
		if (entry.kind == Entry.CHOICE) {
			var index = entry.labels.indexOf(Std.string(value));
			changed = index < 0 ? entry.defaultValue : entry.values[index];
		} else if (entry.kind == Entry.SLIDER) {
			var number:Float = value;
			changed = Math.isNaN(number) ? entry.defaultValue : number;
		} else {
			changed = value == true;
		}
		if (changed == entry.value)
			return;
		entry.value = changed;
		entry.owner.save();
		Hub.emit(entry.event, changed);
	}

	/** A mod sets its own option: through the game's settings when the entry is in, so the menu shows it. */
	static function set(entry:Entry, value:Dynamic):Void {
		if (value == entry.value)
			return;
		if (model != null && entry.definition != null) {
			var previous:Dynamic = entry.value;
			entry.value = value;
			var shown:Dynamic = modelValue(entry);
			entry.value = previous;
			model.setValue(entry.definition.id, shown);
			return;
		}
		entry.value = value;
		entry.owner.save();
		Hub.emit(entry.event, value);
	}

	/** A button of the menu was pressed. */
	static function pressed(entry:Entry):Void {
		if (entry.owner.core.alive)
			Hub.emit(entry.event, null);
	}

	/** A key went down: the action it is for is pressed, unless the settings menu is taking it. */
	static function keyDown(code:UInt):Bool {
		hideFailed();
		var key:Int = code;
		if (key == 0 || picking())
			return false;
		var entry = answering(key);
		if (entry == null || !listened(entry.event))
			return false;
		Hub.emit(entry.event, null);
		return true;
	}

	/**
	 * The action a key is for as the modifiers stand: of those bound to it whose modifiers are held, the
	 * one that asks for the most, the first declared when several do. The others stay silent.
	 */
	static function answering(key:Int):Null<Entry> {
		var best:Null<Entry> = null;
		for (mod in mods) {
			if (!mod.core.alive)
				continue;
			for (entry in mod.entries)
				if (entry.kind == Entry.KEY && (entry.key == key || entry.alternate == key) && modifiersHeld(entry)
					&& (best == null || entry.modifiers() > best.modifiers()))
					best = entry;
		}
		return best;
	}

	static function listened(event:String):Bool {
		var list = Hub.listeners.get(event);
		if (list == null)
			return false;
		for (subscription in list)
			if (subscription.active)
				return true;
		return false;
	}

	static function picking():Bool {
		var facade = Hub.facade();
		if (facade == null || facade.menuNavigationController == null)
			return false;
		var layer = facade.menuNavigationController.getTopUILayer();
		return layer == MENU_LAYER || layer == RESET_LAYER;
	}

	static function modifiersHeld(entry:Entry):Bool {
		return (!entry.shift || shiftDown) && (!entry.ctrl || ctrlDown) && (!entry.alt || altDown);
	}

	static function isHeld(entry:Entry):Bool {
		return (entry.key != 0 && held.exists(entry.key) && answering(entry.key) == entry)
			|| (entry.alternate != 0 && held.exists(entry.alternate) && answering(entry.alternate) == entry);
	}

	static function modifiersLabel(entry:Entry):String {
		return (entry.ctrl ? "CTRL+" : "") + (entry.alt ? "ALT+" : "") + (entry.shift ? "SHIFT+" : "");
	}

	/** What is bound, as the menu names keys: "SHIFT+R", empty when nothing is. */
	static function keyLabel(entry:Entry):String {
		var key = entry.key != 0 ? entry.key : entry.alternate;
		return key == 0 ? "" : modifiersLabel(entry) + KeyNames.displayName(key);
	}
}
