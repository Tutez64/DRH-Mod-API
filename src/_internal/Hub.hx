package mods.api._internal;

import actor.ActorGameObject;
import actor.stateMachine.ActorDeadState;
import brain.gameObject.GameObject;
import brain.stateMachine.State;
import brain.stateMachine.StateMachine;
import dBGlobals.DBGlobal;
import distributedObjects.DistributedDungeonFloor;
import distributedObjects.DistributedDungeonSummary;
import distributedObjects.HeroGameObject;
import distributedObjects.HeroGameObjectOwner;
import distributedObjects.NPCGameObject;
import distributedObjects.PlayerGameObject;
import distributedObjects.PlayerGameObjectOwner;
import facade.DBFacade;
import modding.ModContext;
import modding.ModSubscription;
import mods.api.account.Account;
import mods.api.dungeon.ChatMessage;
import mods.api.dungeon.Dungeon;
import mods.api.dungeon.Floor;
import mods.api.dungeon.Hero;
import mods.api.dungeon.Monster;
import mods.api.dungeon.Player;
import mods.api.State;
import mods.api.Subscription;
import openfl.display.DisplayObjectContainer;
import openfl.display.Sprite;
import openfl.geom.Point;
import stateMachine.mainStateMachine.LoadingScreenState;
import stateMachine.mainStateMachine.TownState;
import town.MapTownSubState;

/**
 * The `api` mod's shared side: the live state, the game's facade, and every mod's subscriptions. Not
 * for mods: they go through `Context`.
 */
@:allow(mods.api)
class Hub {
	static inline final HERO_SPAWNED = "heroSpawned";

	static inline final HERO_DESPAWNED = "heroDespawned";

	static inline final HERO_HURT = "heroHurt";

	static inline final MONSTER_SPAWNED = "monsterSpawned";

	static inline final MONSTER_HURT = "monsterHurt";

	static inline final MONSTER_DESPAWNED = "monsterDespawned";

	/** The game's own event for an actor's hit points, sent each time they are set, under a name that ends with the actor's id. */
	static inline final HP_UPDATE = "HpEvent_HP_UPDATE_";

	/** Seconds after a hero spawned during which its hit points are corrected, not changed. */
	static inline final SETTLING = 0.1;

	/** The game's own event for a line of the chat, under a name that ends with its player's account. */
	static inline final CHAT_UPDATE = "ChatEvent_INCOMING_CHAT_UPDATE_";

	static inline final CHAT = "chat";

	static inline final DUNGEON_END = "dungeonEnd";

	static inline final FLOOR_ENTER = "floorEnter";

	static inline final FLOOR_EXIT = "floorExit";

	static inline final TABLES_LOADED = "tablesLoaded";

	static inline final TOWN_ENTER = "townEnter";

	static inline final TOWN_EXIT = "townExit";

	static inline final KEY_DOWN = "keyDown";

	/** The `api` mod's own core context. */
	static var core:Null<ModContext>;

	static var state:State = new State();

	/** Every mod's core context under its id, the `api`'s own included, from the moment it starts. */
	static var started:Map<String, ModContext> = new Map();

	/** The same contexts in the order they started, which is the load order. */
	static var order:Array<ModContext> = [];

	static var listeners:Map<String, Array<Subscription>> = new Map();

	static var keysHooked:Bool = false;

	/** Between the town's enter and exit. */
	static var inTown:Bool = false;

	/** While the world map is open in town. */
	static var onMap:Bool = false;

	/** The hero selected as the server last answered: another one selected now is still being saved. */
	static var savedAvatar:UInt = 0;

	/** What waits for the selected hero to be saved. */
	static var afterSave:Array<Void->Void> = [];

	/** Heroes on a floor now, by object id. */
	static var heroes:Map<String, Hero> = new Map();

	/** Players met in the dungeon in progress, by account. Emptied when it is left, for the town or for another dungeon. */
	static var players:Map<String, Player> = new Map();

	/** The players who just left, and when. */
	static var lastLeft:Array<Player> = [];

	static var lastLeftAt:Float = 0;

	/** What listens to the chat of each player's object, by account. */
	static var chatters:Map<String, Dynamic> = new Map();

	static var floors:Map<String, Floor> = new Map();

	/** The NPCs ready on each floor now, by the floor's object id: what `Floor.monsters` picks from. */
	static var foes:Map<String, Array<Foe>> = new Map();

	/** The same NPCs by their own object id. */
	static var foesById:Map<String, Foe> = new Map();

	/** Floors ready without their tiles yet, which the server sends after them from the second floor on. */
	static var tileless:Array<DistributedDungeonFloor> = [];

	/** Listens to the fields the server sends while a floor waits for its tiles. */
	static var tilesWatch:Null<ModSubscription>;

	/** A mod starts: it can be asked about from now on. */
	static function know(ctx:ModContext):Void {
		started.set(@:privateAccess ctx.id, ctx);
		order.push(ctx);
	}

	/** Whether the mod of that id started and has not failed since. */
	static function active(id:String):Bool {
		var ctx = id == null ? null : started.get(id);
		return ctx != null && ctx.alive;
	}

	static function start(ctx:ModContext):Void {
		core = ctx;
		know(ctx);
		ctx.onObjectReady(objectReady);
		ctx.onObjectGone(objectGone);
		ctx.onStateEnter(stateEnter);
		ctx.onStateExit(stateExit);
		ctx.onTablesLoaded(function() emit(TABLES_LOADED, null));
	}

	/** The core's ready objects, as the api's events: a hero always after its floor. */
	static function objectReady(object:GameObject):Void {
		if (Std.isOfType(object, HeroGameObject))
			heroSpawned(cast object);
		else if (Std.isOfType(object, NPCGameObject))
			foeReady(cast object);
		else if (Std.isOfType(object, DistributedDungeonFloor))
			floorReady(cast object);
		else if (Std.isOfType(object, PlayerGameObject))
			playerReady(cast object);
		else if (Std.isOfType(object, DistributedDungeonSummary))
			dungeonEnded(cast object);
	}

	/** While the object is still whole. */
	static function objectGone(object:GameObject):Void {
		if (Std.isOfType(object, HeroGameObject))
			heroDespawned(cast object);
		else if (Std.isOfType(object, NPCGameObject))
			foeGone(cast object);
		else if (Std.isOfType(object, DistributedDungeonFloor))
			floorExit(cast object);
		else if (Std.isOfType(object, PlayerGameObject))
			playerGone(cast object);
	}

	static function stateEnter(machine:StateMachine, state:State):Void {
		Options.hideFailed();
		MenuButtons.stateEnter(state);
		if (Std.isOfType(state, TownState))
			townEnter();
		else if (Std.isOfType(state, MapTownSubState))
			onMap = true;
		// The end screen's next dungeon goes there without the town.
		else if (Std.isOfType(state, LoadingScreenState))
			leaveDungeon();
		else if (Std.isOfType(state, ActorDeadState)) {
			var dead:ActorDeadState = cast state;
			foeDied(@:privateAccess dead.mActorGameObject);
		}
	}

	static function stateExit(machine:StateMachine, state:State):Void {
		MenuButtons.stateExit(state);
		if (Std.isOfType(state, TownState)) {
			inTown = false;
			// Up to DRH 21, the map's own exit is not told when the town is left from it.
			onMap = false;
			emit(TOWN_EXIT, null);
		} else if (Std.isOfType(state, MapTownSubState))
			onMap = false;
	}

	static function ready():Void {
		state.setAccount(Account.from(facade()));
		savedAvatar = selectedAvatar();
		// The game sends it on each answer of the server about the account, the selected hero read from it.
		var facade = facade();
		if (facade != null)
			facade.eventManager.addEventListener("ACTIVE_AVATAR_CHANGED_EVENT", function(_) {
				savedAvatar = selectedAvatar();
				var waiting = afterSave;
				afterSave = [];
				for (run in waiting)
					run();
			});
	}

	static function selectedAvatar():UInt {
		var facade = facade();
		var account = facade == null ? null : facade.dbAccountInfo;
		return account == null || account.activeAvatarInfo == null ? 0 : account.activeAvatarInfo.id;
	}

	/** Runs `run` once the selected hero is saved: now, or on the server's answer. */
	static function whenSaved(run:Void->Void):Void {
		if (selectedAvatar() == savedAvatar)
			run();
		else
			afterSave.push(run);
	}

	/** The game's facade, null before `ready`. */
	static function facade():Null<DBFacade> {
		return core == null ? null : core.facade;
	}

	/** The overlay's root, above every mod's own layer. */
	static function top():Null<DisplayObjectContainer> {
		return core == null || core.overlay == null ? null : core.overlay.parent;
	}

	/** Runs a mod's callback from game code, which must not see its error. */
	static function safely(handler:Null<Void->Void>):Void {
		if (handler == null)
			return;
		try {
			handler();
		} catch (e:Dynamic) {
			log("callback: " + Std.string(e));
		}
	}

	static function log(message:String):Void {
		if (core != null)
			core.log(message);
	}

	static function listen(owner:ModContext, event:String, handler:Dynamic):Subscription {
		if (handler == null)
			throw event + ": handler is null";
		// The core only routes keys while someone listens, so the api mod listens on the first request.
		if (event == KEY_DOWN && !keysHooked && core != null) {
			keysHooked = true;
			core.onKeyDown(keyDown);
		}
		var list = listeners.get(event);
		if (list == null) {
			list = [];
			listeners.set(event, list);
		}
		var subscription = new Subscription(owner, event, handler);
		list.push(subscription);
		return subscription;
	}

	static function unlisten(subscription:Subscription):Void {
		var list = listeners.get(subscription.event);
		if (list != null)
			list.remove(subscription);
	}

	/** Calls every live handler of an event; a throw is logged under the mod that subscribed. */
	static function emit(event:String, payload:Dynamic):Void {
		var list = listeners.get(event);
		if (list == null)
			return;
		for (subscription in list.copy()) {
			if (!subscription.active)
				continue;
			try {
				subscription.call(payload);
			} catch (e:Dynamic) {
				subscription.owner.log(event + ": " + Std.string(e));
			}
		}
	}

	/** The key is kept when any handler keeps it. */
	static function keyDown(key:UInt):Bool {
		var list = listeners.get(KEY_DOWN);
		if (list == null)
			return false;
		var kept = false;
		for (subscription in list.copy()) {
			if (!subscription.active)
				continue;
			try {
				if (subscription.call(key) == true)
					kept = true;
			} catch (e:Dynamic) {
				subscription.owner.log(KEY_DOWN + ": " + Std.string(e));
			}
		}
		return kept;
	}

	static function heroSpawned(object:HeroGameObject):Void {
		var key = Std.string(object.id);
		if (heroes.exists(key))
			return;
		// A hero always comes after its floor, tiles or not.
		var floor = object.distributedDungeonFloor;
		if (floor != null && tileless.indexOf(floor) >= 0) {
			log("floor " + floor.id + " entered without its tiles");
			floorEnter(floor);
		}
		var local = Std.isOfType(object, HeroGameObjectOwner);
		var account:UInt = object.playerID;
		var player:Null<Player> = null;
		if (account != 0) {
			player = players.get(Std.string(account));
			if (player == null) {
				player = new Player(account, local);
				players.set(Std.string(account), player);
				state.addPlayer(player);
			}
		}
		var hero = new Hero(object, local, player);
		if (player != null)
			player.setHero(hero);
		heroes.set(key, hero);
		state.addHero(hero);
		emit(HERO_SPAWNED, hero);
		hookHero(hero);
	}

	/**
	 * A player's object, whose id is their account, lives from one floor to the next, unlike their hero:
	 * the server takes it away when they leave the dungeon, and the end screen greys them then.
	 */
	static function playerReady(object:PlayerGameObject):Void {
		setLeft(object.id, false);
		var facade = facade();
		var key = Std.string(object.id);
		if (facade == null || chatters.exists(key))
			return;
		var listener:Dynamic = function(event:Dynamic) chatted(object, event.message);
		chatters.set(key, listener);
		facade.eventManager.addEventListener(CHAT_UPDATE + key, listener);
	}

	static function playerGone(object:PlayerGameObject):Void {
		if (Std.isOfType(object, PlayerGameObjectOwner))
			stayed();
		else
			setLeft(object.id, true);
		var facade = facade();
		var key = Std.string(object.id);
		var listener:Dynamic = chatters.get(key);
		if (facade == null || listener == null)
			return;
		chatters.remove(key);
		facade.eventManager.removeEventListener(CHAT_UPDATE + key, listener);
	}

	/** Where an actor is drawn on a mod's layer now: its own position only moves at the game's ticks. */
	static function placeOf(layer:Sprite, id:UInt):Null<Point> {
		var facade = facade();
		var actor = facade == null ? null : Std.downcast(facade.gameObjectManager.getReferenceFromId(id), ActorGameObject);
		if (actor == null || actor.isDestroyed || actor.view == null || actor.view.root == null)
			return null;
		return toOverlay(layer, actor.view.root.x, actor.view.root.y);
	}

	static function setLeft(account:UInt, left:Bool):Void {
		if (haxe.Timer.stamp() - lastLeftAt > 0.1)
			lastLeft = [];
		var player = players.get(Std.string(account));
		if (player == null || player.local)
			return;
		player.left = left;
		if (left) {
			lastLeft.push(player);
			lastLeftAt = haxe.Timer.stamp();
		}
	}

	/**
	 * The local player leaves: the server took the others away just before, in the same message, and they
	 * did not leave. Those who did are long gone: 1.8 s at the least, over 54 recordings.
	 */
	static function stayed():Void {
		if (haxe.Timer.stamp() - lastLeftAt < 0.1)
			for (player in lastLeft)
				player.left = false;
		lastLeft = [];
	}

	static function chatted(object:PlayerGameObject, line:Null<String>):Void {
		if (line == null || !heard(CHAT))
			return;
		var name = object.screenName;
		emit(CHAT, new ChatMessage(object.id, name == null ? "" : name, Std.isOfType(object, PlayerGameObjectOwner), line,
			players.get(Std.string(object.id))));
	}

	/** The results arrive, the dungeon's last floor still there or not. */
	static function dungeonEnded(summary:DistributedDungeonSummary):Void {
		var dungeon = state.dungeon;
		if (dungeon == null || dungeon.ended)
			return;
		dungeon.end(summary.dungeonSuccess != 0);
		MenuButtons.dungeonEnded();
		emit(DUNGEON_END, dungeon);
	}

	/** Where a point of the world is on a mod's layer now, null without a floor. */
	static function toOverlay(layer:Sprite, x:Float, y:Float):Null<Point> {
		var facade = facade();
		if (facade == null || state.floor == null)
			return null;
		return layer.globalToLocal(facade.sceneGraphManager.worldTransformNode.localToGlobal(new Point(x, y)));
	}

	static function heroDespawned(object:HeroGameObject):Void {
		var key = Std.string(object.id);
		var hero = heroes.get(key);
		if (hero == null)
			return;
		unhookHero(hero);
		hero.leave();
		heroes.remove(key);
		state.removeHero(hero);
		emit(HERO_DESPAWNED, hero);
		hero.detach();
	}

	/**
	 * Listens to a hero's hit points, told when they changed. The server may first send those of another
	 * hero, or none, for one who joins a floor under way, and corrects them at once: within 11 ms, over
	 * 107 recordings. Nobody was hurt then.
	 */
	static function hookHero(hero:Hero):Void {
		var facade = facade();
		if (facade == null)
			return;
		var hookedAt = haxe.Timer.stamp();
		hero.toldHp = hero.hp;
		hero.listener = function(event:Dynamic) {
			var hp:UInt = event.hp;
			if (hp == hero.toldHp)
				return;
			hero.toldHp = hp;
			if (haxe.Timer.stamp() - hookedAt >= SETTLING)
				emit(HERO_HURT, hero);
		};
		facade.eventManager.addEventListener(HP_UPDATE + Std.string(hero.id), hero.listener);
	}

	static function unhookHero(hero:Hero):Void {
		var facade = facade();
		if (facade == null || hero.listener == null)
			return;
		facade.eventManager.removeEventListener(HP_UPDATE + Std.string(hero.id), hero.listener);
		hero.listener = null;
	}

	/** An NPC is ready on its floor, which may not have entered yet: its mods hear of it once it has. */
	static function foeReady(object:NPCGameObject):Void {
		var floor = object.distributedDungeonFloor;
		if (floor == null)
			return;
		var key = Std.string(floor.id);
		var list:Null<Array<Foe>> = foes.get(key);
		if (list == null) {
			list = [];
			foes.set(key, list);
		}
		var foe = new Foe(object);
		list.push(foe);
		foesById.set(Std.string(foe.id), foe);
		if (floors.exists(key))
			tellFoe(foe, floor);
	}

	/** Tells the mods of an enemy of the heroes, once. */
	static function tellFoe(foe:Foe, floor:DistributedDungeonFloor):Void {
		if (foe.told)
			return;
		var avatar = floor.activeOwnerAvatar;
		if (!foe.living(avatar == null ? (DBGlobal.TEAM_1 : Int) : avatar.team))
			return;
		foe.told = true;
		hookFoe(foe);
		if (heard(MONSTER_SPAWNED))
			emit(MONSTER_SPAWNED, foe.copy());
	}

	/** Tells the mods an enemy they were told of is no longer one, once: dead, gone, or its floor over. */
	static function untellFoe(foe:Foe):Void {
		if (!foe.told || foe.left)
			return;
		foe.left = true;
		unhookFoe(foe);
		if (heard(MONSTER_DESPAWNED))
			emit(MONSTER_DESPAWNED, foe.last());
	}

	static function foeDied(object:Dynamic):Void {
		if (object == null)
			return;
		var foe:Null<Foe> = foesById.get(Std.string(object.id));
		if (foe != null)
			untellFoe(foe);
	}

	static function foeGone(object:NPCGameObject):Void {
		var key = Std.string(object.id);
		var foe:Null<Foe> = foesById.get(key);
		if (foe == null)
			return;
		untellFoe(foe);
		foesById.remove(key);
		for (list in foes) {
			var known:Array<Foe> = list;
			if (known.remove(foe))
				return;
		}
	}

	/** Listens to a told monster's hit points, which a read of the floor's monsters then has without asking the game. */
	static function hookFoe(foe:Foe):Void {
		var facade = facade();
		if (facade == null || foe.listener != null)
			return;
		foe.setHp(foe.npc.hitPoints);
		foe.listener = function(event:Dynamic) hpSet(foe, event.hp);
		facade.eventManager.addEventListener(HP_UPDATE + Std.string(foe.id), foe.listener);
	}

	static function unhookFoe(foe:Foe):Void {
		var facade = facade();
		if (facade == null || foe.listener == null)
			return;
		facade.eventManager.removeEventListener(HP_UPDATE + Std.string(foe.id), foe.listener);
		foe.listener = null;
	}

	/** The game set a monster's hit points: told when they changed. */
	static function hpSet(foe:Foe, hp:UInt):Void {
		if (hp == foe.hp)
			return;
		foe.setHp(hp);
		if (heard(MONSTER_HURT))
			emit(MONSTER_HURT, foe.last());
	}

	/** Whether a mod listens to an event, so that nothing is made for none. */
	static function heard(event:String):Bool {
		var list = listeners.get(event);
		return list != null && list.length > 0;
	}

	/** A floor enters once it has its tiles. */
	static function floorReady(object:DistributedDungeonFloor):Void {
		if (hasTiles(object)) {
			floorEnter(object);
			return;
		}
		tileless.push(object);
		if (tilesWatch == null && core != null)
			tilesWatch = core.onFieldReceived(fieldReceived);
	}

	static function fieldReceived(object:GameObject, field:UInt, name:String):Void {
		var floor = Std.downcast(object, DistributedDungeonFloor);
		if (floor != null && tileless.indexOf(floor) >= 0 && hasTiles(floor))
			floorEnter(floor);
	}

	static function hasTiles(object:DistributedDungeonFloor):Bool {
		var tiles = @:privateAccess object.mTileNetworkComponents;
		return tiles != null && tiles.length > 0;
	}

	/** No longer waiting for its tiles; the watch stops with the last such floor. */
	static function settle(object:DistributedDungeonFloor):Void {
		tileless.remove(object);
		if (tileless.length == 0 && tilesWatch != null) {
			tilesWatch.cancel();
			tilesWatch = null;
		}
	}

	static function floorEnter(object:DistributedDungeonFloor):Void {
		settle(object);
		var floor = new Floor(object);
		floors.set(Std.string(object.id), floor);
		state.setFloor(floor);
		if (state.dungeon == null)
			state.setDungeon(new Dungeon(object));
		emit(FLOOR_ENTER, floor);
		var known:Null<Array<Foe>> = foes.get(Std.string(object.id));
		if (known != null)
			for (foe in known.copy())
				tellFoe(foe, object);
	}

	static function floorExit(object:DistributedDungeonFloor):Void {
		settle(object);
		var key = Std.string(object.id);
		var known:Null<Array<Foe>> = foes.get(key);
		foes.remove(key);
		if (known != null)
			for (foe in known) {
				untellFoe(foe);
				foesById.remove(Std.string(foe.id));
			}
		var floor = floors.get(key);
		if (floor == null)
			return;
		floors.remove(key);
		if (state.floor == floor) {
			var next:Null<Floor> = null;
			for (other in floors)
				next = other;
			state.setFloor(next);
		}
		emit(FLOOR_EXIT, floor);
	}

	static function townEnter():Void {
		inTown = true;
		leaveDungeon();
		emit(TOWN_ENTER, null);
	}

	static function leaveDungeon():Void {
		players = new Map();
		state.clearPlayers();
		state.setDungeon(null);
	}
}
