package mods.api;

import collections.Map as GameMap;
import gameMasterDictionary.GMMap;

/**
 * Reads and writes a dictionary of the game, met [beyond the `api`](#beyond-the-api): an `ASDictionary`
 * in its classes or, since 1.8, a `Map` (`dbAccountInfo.friendInfos`) or a `GMMap` (`gameMaster.heroById`).
 * A mod using this is `extends`.
 *
 * An `ASDictionary` keeps the entries whose key is a text, a number or a boolean apart from the others. A
 * mod's own `dictionary[key]`, `get`, `set`, `exists`, `remove`, `keys` and loops on it do not reach them:
 * what the game wrote the mod does not see, and what a mod writes the game does not find. These reach
 * every entry, whatever its key. Anything that is not a dictionary is refused with a throw.
 *
 * Read a `Map` or a `GMMap` with `get` rather than with its own `itemFor`: for a key without an entry,
 * `itemFor` gives a mod an object that is not null, and what is then called on it fails.
 *
 * @since 1.4
 */
class Dictionaries {
	/** The game's own functions, reached by name: its dictionary type has no form a mod can name. */
	static var game:Dynamic = Type.resolveClass("_ASDictionary.ASDictionary_Impl_");

	/** What the game takes for a dictionary: any map, under the name it has once built. */
	static var type:Dynamic = Type.resolveClass("haxe.IMap");

	static var getIn:Dynamic = Reflect.field(game, "getIn");

	static var setIn:Dynamic = Reflect.field(game, "setIn");

	static var existsIn:Dynamic = Reflect.field(game, "existsIn");

	static var removeIn:Dynamic = Reflect.field(game, "removeIn");

	static var keysIn:Dynamic = Reflect.field(game, "keysIn");

	static var valuesIn:Dynamic = Reflect.field(game, "valuesIn");

	/** The value under the key, null when there is none. */
	public static function get(dictionary:Dynamic, key:Dynamic):Dynamic {
		if (!exists(dictionary, key))
			return null;
		return isMap(dictionary) ? dictionary.itemFor(key) : Reflect.callMethod(game, getIn, [dictionary, key]);
	}

	/** Puts the value under the key. */
	public static function set(dictionary:Dynamic, key:Dynamic, value:Dynamic):Void {
		if (!isMap(dictionary))
			Reflect.callMethod(game, setIn, [checked(dictionary), key, value]);
		else if (!dictionary.add(key, value)) {
			// The key has an entry already. A GMMap has no function to replace it.
			if (Std.isOfType(dictionary, GMMap))
				set(dictionary.mDict, key, value);
			else
				dictionary.replaceFor(key, value);
		}
	}

	/** Whether there is an entry under the key. */
	public static function exists(dictionary:Dynamic, key:Dynamic):Bool {
		return isMap(dictionary) ? dictionary.hasKey(key) : Reflect.callMethod(game, existsIn, [checked(dictionary), key]);
	}

	/** Removes the entry; whether there was one. */
	public static function remove(dictionary:Dynamic, key:Dynamic):Bool {
		if (!isMap(dictionary))
			return Reflect.callMethod(game, removeIn, [checked(dictionary), key]);
		if (!dictionary.hasKey(key))
			return false;
		dictionary.removeKey(key);
		return true;
	}

	/** Every key. A copy. */
	public static function keys(dictionary:Dynamic):Array<Dynamic> {
		return isMap(dictionary) ? dictionary.keysToArray() : collect(Reflect.callMethod(game, keysIn, [checked(dictionary)]));
	}

	/** Every value. A copy. */
	public static function values(dictionary:Dynamic):Array<Dynamic> {
		return isMap(dictionary) ? dictionary.toArray() : collect(Reflect.callMethod(game, valuesIn, [checked(dictionary)]));
	}

	/** Whether it is one of the game's classes around a dictionary, which share the names of their functions. */
	static function isMap(dictionary:Dynamic):Bool {
		return Std.isOfType(dictionary, GameMap) || Std.isOfType(dictionary, GMMap);
	}

	static function checked(dictionary:Dynamic):Dynamic {
		if (!Std.isOfType(dictionary, type))
			throw "not a dictionary: " + Std.string(dictionary);
		return dictionary;
	}

	static function collect(iterator:Iterator<Dynamic>):Array<Dynamic> {
		var all:Array<Dynamic> = [];
		while (iterator.hasNext())
			all.push(iterator.next());
		return all;
	}
}
