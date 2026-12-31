package novasthings.objects;

import flixel.FlxBasic;
import novasthings.objects.effects.GhostEffect;
import novasthings.objects.effects.ShadowEffect;
import objects.Character;
import objects.Character3D;
import objects.Note;

/**
 * All of the extra events and note types, away from the ones of the engine.
 *
 * To add another event, put it on `list` (so the Chart Editor shows it) and on `eventCalled`.
 * If a mod has a script for an event with the same name, only the script gets used.
 */
class CustomEvents extends BaseStage
{
	/** Name and description of each event **/
	public static final list:Array<Array<String>> = [
		['Cinematic Bars', "Value 1: Seconds that the bars take to move,\nand how long until they leave (ex. \"2, 4\")\n\nValue 2: The distance the bars move, up to 200"],
		['Edit Ghost Notes', "Changes the notes with the \"Ghost Effect\" type.\n\nValue 1: If the ghost should be colored, and\nif it can use the note colors of the character.\nDefault: \"true, true\"\n\nValue 2: Seconds that it lasts, and how far it slides\n(0 makes it shrink instead). Default: \"0.4, 90\""],
		['Spawn Shadow', "Value 1: Character, Tag, Color\nValue 2: Y Distance, Amount of Shadows (Max 10),\nMovement Speed\n\nThe tag is any name, \"Remove Shadow\" needs it.\n\nEx.\nValue 1: bf, shade, #00F0FF\nValue 2: 100, 10, 4"],
		['Remove Shadow', "Value 1: Tag\n\nIt needs to be the same one that was used to spawn it.\nLeave it empty to remove all of them."],
		['Look At Camera', "Makes the head of a 3D character follow the camera.\n\nValue 1: Character, and how much (from 0 to 1)\nEx. \"dad, 0.6\". With only the character it goes back\nto normal.\n\nValue 2: Seconds that it takes to turn. Default: 0.4"],
		FightMode.EVENT
	];

	/** Note types for the Chart Editor **/
	public static final noteTypes:Array<String> = ['Ghost Effect', 'Ghost Effect Alt'];

	public var shadowEffects:Array<ShadowEffect> = [];

	override function create()
		GhostEffect.reset();

	override function eventCalled(eventName:String, value1:String, value2:String, flValue1:Null<Float>, flValue2:Null<Float>, strumTime:Float)
	{
		if (hasScript(eventName)) return;

		var first:Array<String> = split(value1);
		var second:Array<String> = split(value2);
		switch (eventName)
		{
			case 'Cinematic Bars', 'Cinematics':
				cinematicBars(number(first[0], 0), number(first[1], 0), number(second[0], 0));

			case 'Edit Ghost Notes':
				if (notEmpty(first[0])) GhostEffect.coloredGhost = first[0].toLowerCase() == 'true';
				if (notEmpty(first[1])) GhostEffect.arrowColorGhost = first[1].toLowerCase() == 'true';
				GhostEffect.tweenTime = number(second[0], GhostEffect.tweenTime);
				GhostEffect.slideDistance = number(second[1], GhostEffect.slideDistance);

			case 'Spawn Shadow':
				spawnShadow(first, second);

			case 'Remove Shadow':
				for (effect in shadowEffects.copy())
				{
					if (value1.trim() != '' && effect.tag != value1.trim()) continue;
					effect.leave();
					shadowEffects.remove(effect);
				}

			#if cpp
			case 'Look At Camera':
				var char:Character = findCharacter(first[0]);
				if (!Std.isOfType(char, Character3D)) return;
				var amount:Null<Float> = notEmpty(first[1]) ? FlxMath.bound(number(first[1], 0), 0, 1) : null;
				cast(char, Character3D).lookAtCamera(amount, number(second[0], 0.4) / game.playbackRate);
			#end
		}
	}

	override function goodNoteHit(note:Note)
		noteHit(note, boyfriend);

	override function opponentNoteHit(note:Note)
		noteHit(note, dad);

	function noteHit(note:Note, char:Character)
	{
		if (note.isSustainNote || !noteTypes.contains(note.noteType)) return;
		if (note.gfNote) char = gf;
		if (char != null) addBehind(char, GhostEffect.createGhost(char, note));
	}

	// ---- Cinematic Bars

	static inline final BAR_HEIGHT:Int = 350;
	var upperBar:FlxSprite;
	var lowerBar:FlxSprite;
	var barsTimer:FlxTimer;

	function cinematicBars(speed:Float, wait:Float, distance:Float)
	{
		distance = FlxMath.bound(distance, 0, 200);
		if (speed <= 0 || distance <= 0) return;
		speed /= game.playbackRate;
		wait /= game.playbackRate;

		if (upperBar == null)
		{
			// Wider than the screen, so zooming out or shaking it doesn't show the borders
			upperBar = new FlxSprite(-110, -BAR_HEIGHT).makeGraphic(1, 1, FlxColor.BLACK);
			lowerBar = new FlxSprite(-110, FlxG.height).makeGraphic(1, 1, FlxColor.BLACK);
			for (bar in [upperBar, lowerBar])
			{
				bar.setGraphicSize(FlxG.width + 220, BAR_HEIGHT);
				bar.updateHitbox();
				bar.scrollFactor.set();
				bar.cameras = [camHUD];
				add(bar);
			}
		}

		barsTimer?.cancel();
		moveBars(speed, distance, 0, FlxEase.quadOut);
		barsTimer = new FlxTimer().start(speed + Math.max(0, wait), function(_) moveBars(speed, 0, ClientPrefs.data.healthBarAlpha, FlxEase.quadIn));
	}

	function moveBars(time:Float, distance:Float, hudAlpha:Float, ease:Float->Float)
	{
		FlxTween.cancelTweensOf(upperBar);
		FlxTween.cancelTweensOf(lowerBar);
		FlxTween.tween(upperBar, {y: distance - BAR_HEIGHT}, time, {ease: ease});
		FlxTween.tween(lowerBar, {y: FlxG.height - distance}, time, {ease: ease});
		for (object in [game.healthBar, game.iconP1, game.iconP2])
		{
			FlxTween.cancelTweensOf(object, ['alpha']);
			FlxTween.tween(object, {alpha: hudAlpha}, time / 2);
		}
	}

	// ---- Shadows

	function spawnShadow(first:Array<String>, second:Array<String>)
	{
		var char:Character = findCharacter(first[0]);
		if (char == null) return;

		var color:Null<FlxColor> = notEmpty(first[2]) ? FlxColor.fromString(first[2]) : null;
		if (color == null) color = 0xFF009CB1;
		var amount:Int = Std.int(FlxMath.bound(number(second[1], 3), 1, 10));
		var effect:ShadowEffect = new ShadowEffect(char, color, number(second[0], 20), first[1] != null ? first[1] : '', amount, number(second[2], 2));
		shadowEffects.push(effect);
		addBehind(char, effect);
	}

	function findCharacter(name:String):Character
	{
		switch (name != null ? name.toLowerCase() : '')
		{
			case 'dad', 'enemy', 'opponent':
				return dad;
			case 'gf', 'girlfriend':
				return gf;
			case 'bf', 'player', 'boyfriend':
				return boyfriend;
			default: // Characters that were made by scripts
				var object:Dynamic = game.variables.get(name);
				return Std.isOfType(object, Character) ? object : null;
		}
	}

	// ---- Helpers

	function addBehind(char:Character, object:FlxBasic)
	{
		if (char == dad) addBehindDad(object);
		else if (char == gf) addBehindGF(object);
		else if (char == boyfriend) addBehindBF(object);
		else insert(Std.int(Math.max(0, members.indexOf(char))), object);
	}

	function hasScript(eventName:String):Bool
	{
		#if LUA_ALLOWED
		for (script in game.luaArray)
			if (script.scriptName.endsWith('custom_events/$eventName.lua')) return true;
		#end
		#if HSCRIPT_ALLOWED
		for (script in game.hscriptArray)
			if (script.origin != null && script.origin.endsWith('custom_events/$eventName.hx')) return true;
		#end
		return false;
	}

	public static function split(value:String):Array<String>
		return value != null ? [for (part in value.split(',')) part.trim()] : [];

	static inline function notEmpty(value:String):Bool
		return value != null && value.length > 0;

	public static function number(value:String, other:Float):Float
	{
		var result:Float = value != null ? Std.parseFloat(value) : Math.NaN;
		return Math.isNaN(result) ? other : result;
	}
}
