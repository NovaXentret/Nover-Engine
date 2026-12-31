package novasthings.objects;

import objects.Character;
import objects.Character3D;
import objects.Note;
import states.stages.objects.DarnellBlazinHandler;
import states.stages.objects.PicoBlazinHandler;

/**
 * The characters fight each other instead of singing, like on Blazin'. Notes decide who hits and how the other one reacts.
 *
 * It starts by itself on the stage of Blazin' if there's a 3D character, and with the "Fight Mode" event anywhere else.
 * 3D characters get the moves from "data/animations3D/fight.json", unless they have their own ones with the same names.
 * 2D characters need to have them (like "pico-blazin"), or they'll sing like always.
 */
class FightMode extends BaseStage
{
	public static final EVENT:Array<String> = ['Fight Mode',
		"The characters fight instead of singing, like on Blazin'.\n3D characters already have the animations for it.\n\nValue 1: on or off\n\nValue 2: Pixels between them, and seconds that\nthey take to get there. Default: \"330, 0.6\"\n\nThe direction of each note chooses the move. The\n\"weekend-1\" note types can be used as well."];

	static inline final SET:String = 'fight';
	/** Degrees between looking at the camera and at the other one **/
	static final ANGLE:Float = 65;
	/** Where the camera stays on Blazin', the characters can't move it **/
	static final CAMERA:Array<Float> = [910, 995];
	/** Breaks between the notes of Blazin' that are longer than this (milliseconds) are in slow motion **/
	static final LONG_BREAK:Float = 3000;
	static final SLOW_SPEED:Float = 0.25;
	/** Seconds of the animations where the last hit of Blazin' freezes, the other ones use the first number **/
	static final FREEZE:Map<String, Float> = ['' => 0.2, 'uppercut' => 0.25, 'uppercutHit' => 0.29, 'uppercutEnd' => 0.9, 'uppercutHitEnd' => 0.9];
	/** How much the camera goes up for that hit, and its zoom compared to the normal one **/
	static final END_CAMERA:Array<Float> = [60, 0.92];

	public var isFighting(default, null):Bool = false;
	/** The stage of Blazin' chooses the moves and the places by itself **/
	var isBlazin:Bool;
	var distance:Float = 330;

	/** The ones that can fight **/
	var fighters:Array<Character> = [];
	/** The characters when this was checked, since they can change during the song **/
	var lastDad:Character;
	var lastBoyfriend:Character;
	var moved:Map<Character, Float> = [];
	/** What the notes were before starting **/
	var changedNotes:Array<{note:Note, animation:Bool, miss:Bool}> = [];

	var picoMoves:PicoBlazinHandler = new PicoBlazinHandler();
	var darnellMoves:DarnellBlazinHandler = new DarnellBlazinHandler();
	var hits:Int = 0;
	var alternate:Bool = false;

	/** When it's in slow motion: start and end, in milliseconds **/
	var breaks:Array<Array<Float>> = [];
	var lastNote:Float = 0;
	var isOver:Bool = false;
	var cameraY:Float = CAMERA[1];

	override function createPost()
	{
		isBlazin = PlayState.curStage == 'phillyBlazin';
		if (!isBlazin) return;
		if (Character3D.is3D(dad) || Character3D.is3D(boyfriend)) start(0, 0);

		var deadChar:String = PlayState.SONG.gameOverChar;
		if (Character3D.is3D(boyfriend) && boyfriend.hasAnimation('firstDeath') && (deadChar == null || deadChar.trim().length < 1))
			substates.GameOverSubstate.characterName = boyfriend.curCharacter; // Instead of Pico

		if (!isFighting) return;
		camFollow.setPosition(CAMERA[0], CAMERA[1]);
		FlxG.camera.focusOn(camFollow.getPosition());
		findBreaks();
	}

	/** Cancels the offsets of the characters, since they depend on the side where they are **/
	function lockCamera()
	{
		var middle = dad.getMidpoint();
		game.opponentCameraOffset = [CAMERA[0] - middle.x - 150 - dad.cameraPosition[0], cameraY - middle.y + 100 - dad.cameraPosition[1]];
		middle = boyfriend.getMidpoint();
		game.boyfriendCameraOffset = [CAMERA[0] - middle.x + 100 + boyfriend.cameraPosition[0], cameraY - middle.y + 100 - boyfriend.cameraPosition[1]];
	}

	function findBreaks()
	{
		var times:Array<Float> = [for (note in unspawnNotes) if (note != null && !note.gfNote && !note.isSustainNote) note.strumTime];
		times.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
		for (i in 1...times.length)
			if (times[i] - times[i - 1] >= LONG_BREAK) breaks.push([times[i - 1], times[i]]);
		if (times.length > 0) lastNote = times[times.length - 1];
	}

	/** Slows down after the last note before the break, and it's back to normal right before the next one **/
	function currentSpeed():Float
	{
		var time:Float = Conductor.songPosition;
		for (part in breaks)
		{
			if (time <= part[0] || time >= part[1]) continue;
			var slow:Float = Math.min(1, Math.min((time - part[0]) / 700, (part[1] - time) / 400));
			return FlxMath.lerp(1, SLOW_SPEED, FlxEase.quadInOut(slow));
		}
		return 1;
	}

	/** The last note of Blazin' was hit or missed **/
	function finish()
	{
		if (isOver) return;
		isOver = true;
		cameraY = CAMERA[1] - END_CAMERA[0];
		lockCamera();
		camFollow.y = cameraY;
		game.defaultCamZoom *= END_CAMERA[1];
	}

	/** The last hit stays like that until the song ends, like the original **/
	function freeze()
	{
		for (char in fighters)
		{
			if (!Character3D.is3D(char) || char.animation.curAnim == null) continue;
			var anim = char.animation.curAnim;
			var name:String = char.getAnimationName();
			if (name.startsWith('idle') || anim.paused) continue;
			if (name.startsWith('uppercut') && char.hasAnimation(name + 'End')) // These ones stay on the floor
			{
				play(char, name + 'End');
				continue;
			}
			var time:Float = FREEZE.get(FREEZE.exists(name) ? name : '');
			if (anim.curFrame >= Math.round(time * backend.model3d.ModelActor.FPS)) anim.pause();
		}
	}

	function setSpeed(speed:Float)
	{
		for (char in fighters)
		{
			if (Character3D.is3D(char)) cast(char, Character3D).speed = speed;
			#if flxanimate
			else if (char.isAnimateAtlas) char.atlas.anim.timeScale = speed;
			#end
		}
	}

	// ---- Game over

	/** An uppercut sends the player flying, right where the fight was **/
	override function gameOverStart(state:substates.GameOverSubstate)
	{
		#if cpp
		if (!isFighting) return;
		setSpeed(1);
		if (state.boyfriend != boyfriend || !Character3D.is3D(boyfriend)) return;
		var player:Character3D = cast boyfriend;
		if (!player.hasAnimation('knockout')) return;
		player.replaceAnimation('firstDeath', 'knockout');
		player.replaceAnimation('deathLoop', 'knockoutLoop', true);
		player.replaceAnimation('deathConfirm', 'knockoutConfirm');
		player.playAnim('firstDeath', true);

		var size:Float = player.height;
		var floor:Float = player.y + size;
		var landing:Float = 0.95; // When the animation touches the floor
		// The camera starts where it was, and goes with them
		@:privateAccess var follow = state.camFollow;
		follow.setPosition(camFollow.x, camFollow.y);
		FlxG.camera.follow(follow, LOCKON, 0.2);
		FlxG.camera.focusOn(camFollow.getPosition());
		FlxTween.tween(follow, {x: player.x + player.width / 2 + size * 0.42}, landing, {ease: FlxEase.sineOut});
		FlxTween.tween(follow, {y: floor - size * 0.24}, landing, {ease: FlxEase.quartIn});
		FlxTween.num(0, 1, landing + 0.1, {}, function(_) player.setFloor(floor));
		FlxTween.tween(player, {x: player.x + size * 0.42}, landing, {ease: FlxEase.sineOut});
		FlxTween.tween(player, {y: player.y - size * 0.3}, landing * 0.45, {
			ease: FlxEase.quadOut,
			onComplete: function(_) FlxTween.tween(player, {y: floor - size}, landing * 0.55, {
				ease: FlxEase.quadIn,
				onComplete: function(_) FlxG.camera.shake(0.008, 0.2)
			})
		});

		// Goes back up when they stand up
		var isUp:Bool = false;
		player.animation.onFrameChange.add(function(name:String, _, _)
		{
			if (isUp || name != 'deathConfirm') return;
			isUp = true;
			FlxTween.tween(follow, {y: camFollow.y + size * 0.15}, 0.7, {ease: FlxEase.quadInOut});
		});

		if (fighters.contains(dad))
		{
			state.add(dad); // The rest of the stage isn't visible anymore
			dad.playAnim('uppercut', true);
			dad.specialAnim = true;
			FlxTween.tween(dad, {alpha: 0}, 0.6, {startDelay: 0.9, onComplete: function(_) state.remove(dad)});
		}
		if (ClientPrefs.data.flashing) FlxG.camera.flash(0x99FFFFFF, 0.25);
		FlxG.camera.shake(0.01, 0.2);
		#end
	}

	override function eventCalled(eventName:String, value1:String, value2:String, flValue1:Null<Float>, flValue2:Null<Float>, strumTime:Float)
	{
		if (eventName != EVENT[0] || isBlazin) return;
		var values:Array<String> = CustomEvents.split(value2);
		var time:Float = CustomEvents.number(values[1], 0.6) / game.playbackRate;
		switch (value1.trim().toLowerCase())
		{
			case 'off', 'false', '0': stop(time);
			default: start(CustomEvents.number(values[0], 330), time);
		}
	}

	public function start(distance:Float, time:Float)
	{
		if (isFighting) stop(0);
		this.distance = distance;
		lastDad = dad;
		lastBoyfriend = boyfriend;
		fighters = [for (char in [dad, boyfriend]) if (char != null && prepare(char, time)) char];
		isFighting = fighters.length > 0;
		if (!isFighting) return;
		if (isBlazin) lockCamera();

		if (!isBlazin)
		{
			setupNotes();
			getCloser(time);
		}
	}

	public function stop(time:Float)
	{
		if (!isFighting) return;
		isFighting = false;
		for (change in changedNotes)
		{
			change.note.noAnimation = change.animation;
			change.note.noMissAnimation = change.miss;
		}
		changedNotes = [];
		for (char => x in moved)
		{
			if (char.scale == null) continue; // Destroyed
			FlxTween.cancelTweensOf(char, ['x']);
			if (time > 0) FlxTween.tween(char, {x: char.x - x}, time, {ease: FlxEase.quadInOut});
			else char.x -= x;
		}
		moved = [];
		for (char in fighters)
		{
			if (char.scale == null) continue;
			char.specialAnim = false;
			#if cpp
			if (Character3D.is3D(char))
			{
				turnTo(cast char, 0, time);
				cast(char, Character3D).restoreIdle();
			}
			#end
			char.dance();
		}
		fighters = [];
	}

	function prepare(char:Character, time:Float):Bool
	{
		#if cpp
		if (Character3D.is3D(char))
		{
			var model:Character3D = cast char;
			// The player looks to the other side, this way both of them are open to the camera
			if (model.modelData.seat != null || !model.addSetAnimations(SET, char.flipX ? '-mirrored' : '')) return false;
			var turn:Float = ANGLE - (model.modelData.angle != null ? model.modelData.angle : 35);
			turnTo(model, char.flipX ? -turn : turn, time);
			char.dance();
			return true;
		}
		#end
		return char.hasAnimation('punchHigh1');
	}

	#if cpp
	static function turnTo(char:Character3D, turn:Float, time:Float)
	{
		FlxTween.cancelTweensOf(char, ['turn']);
		if (time > 0) FlxTween.tween(char, {turn: turn}, time, {ease: FlxEase.quadInOut});
		else char.turn = turn;
	}
	#end

	function setupNotes()
	{
		for (list in [unspawnNotes, game.notes.members])
			for (note in list)
			{
				if (note == null || note.gfNote || !fighters.contains(note.mustPress ? boyfriend : dad)) continue;
				changedNotes.push({note: note, animation: note.noAnimation, miss: note.noMissAnimation});
				note.noAnimation = note.noMissAnimation = true;
			}
	}

	function getCloser(time:Float)
	{
		var gap:Float = boyfriend.getMidpoint().x - dad.getMidpoint().x - distance;
		for (char in [dad, boyfriend])
		{
			var move:Float = (char == dad ? gap : -gap) / 2;
			moved.set(char, move);
			if (time > 0) FlxTween.tween(char, {x: char.x + move}, time, {ease: FlxEase.quadInOut});
			else char.x += move;
		}
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (!isFighting) return;
		if (dad != lastDad || boyfriend != lastBoyfriend) start(distance, 0);
		if (!isBlazin) return;

		setSpeed(currentSpeed());
		if (isOver) freeze();
	}

	// ---- Notes

	override function goodNoteHit(note:Note)
	{
		if (!isFighting || note.gfNote) return;
		if (isBlazin && note.strumTime >= lastNote - 1) finish();
		if (isBlazin) keepMoves();
		else if (hasMove(note))
		{
			picoMoves.noteHit(note);
			darnellMoves.noteHit(note);
			keepMoves();
		}
		else if (!note.isSustainNote) attack(boyfriend, dad, note.noteData, note.rating == 'bad' || note.rating == 'shit');
	}

	override function opponentNoteHit(note:Note)
	{
		if (!isFighting || note.gfNote) return;
		if (isBlazin && note.strumTime >= lastNote - 1) finish();
		if (isBlazin) keepMoves();
		else if (hasMove(note))
		{
			picoMoves.noteMiss(note);
			darnellMoves.noteMiss(note);
			keepMoves();
		}
		else if (!note.isSustainNote) attack(dad, boyfriend, note.noteData, false);
	}

	override function noteMiss(note:Note)
	{
		if (!isFighting || note.gfNote) return;
		if (isBlazin && note.strumTime >= lastNote - 1) finish();
		if (isBlazin) keepMoves();
		else if (hasMove(note))
		{
			picoMoves.noteMiss(note);
			darnellMoves.noteMiss(note);
			keepMoves();
		}
		else if (!note.isSustainNote) punish(note.noteData);
	}

	override function noteMissPress(direction:Int)
	{
		if (!isFighting) return;
		if (isBlazin) keepMoves();
		else
		{
			// Punches the air
			play(dad, FlxG.random.bool() ? 'dodge' : 'block');
			play(boyfriend, punch('punchHigh'));
			toFront(boyfriend);
		}
	}

	static inline function hasMove(note:Note):Bool
		return note.noteType != null && note.noteType.startsWith('weekend-1-');

	/** Left is blocked, down and up hit, and right is dodged **/
	function attack(from:Character, to:Character, direction:Int, weak:Bool)
	{
		var isLow:Bool = direction == 0 || direction == 1;
		var lands:Bool = !weak && (direction == 1 || direction == 2);
		hits = lands ? hits + 1 : hits;
		toFront(from);
		if (lands && hits % 12 == 0) // A big one from time to time
		{
			play(from, 'uppercut');
			play(to, 'uppercutHit');
			shake(0.005, 0.25);
			return;
		}
		play(from, punch(isLow ? 'punchLow' : 'punchHigh'));
		if (lands)
		{
			play(to, hits % 7 == 0 ? 'hitSpin' : (isLow ? 'hitLow' : 'hitHigh'));
			shake(0.0025, 0.15);
		}
		else play(to, direction == 0 && !weak ? 'block' : 'dodge');
	}

	/** The player missed, so they get hit **/
	function punish(direction:Int)
	{
		var isLow:Bool = direction == 0 || direction == 1;
		toFront(dad);
		play(dad, punch(isLow ? 'punchLow' : 'punchHigh'));
		play(boyfriend, isLow ? 'hitLow' : 'hitHigh');
		shake(0.0025, 0.15);
	}

	function punch(name:String):String
	{
		alternate = !alternate;
		return name + (alternate ? '1' : '2');
	}

	function play(char:Character, name:String)
	{
		if (!fighters.contains(char) || !char.hasAnimation(name)) return;
		char.playAnim(name, true);
		char.specialAnim = true; // Goes back to the idle when it ends, and not on the next beat
	}

	/** Same, for the moves that were already chosen **/
	function keepMoves()
	{
		for (char in fighters)
			if (Character3D.is3D(char) && !char.getAnimationName().startsWith('idle')) char.specialAnim = true;
	}

	function shake(amount:Float, time:Float)
		camGame.shake(amount, time);

	function toFront(char:Character)
	{
		var group:FlxSpriteGroup = char == dad ? dadGroup : boyfriendGroup;
		var other:FlxSpriteGroup = char == dad ? boyfriendGroup : dadGroup;
		var from:Int = members.indexOf(group);
		var to:Int = members.indexOf(other);
		if (from < 0 || to < 0 || from > to) return;
		members[to] = group;
		members[from] = other;
	}
}
