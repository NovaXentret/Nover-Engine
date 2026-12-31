package objects;

import objects.Character;
import haxe.Json;
#if cpp
import backend.model3d.AnimationSet3D;
import backend.model3d.ModelActor;
import backend.model3d.Quat;
import backend.model3d.Vec;
#end

/**
 * A character that uses a 3D model (FBX) instead of a spritesheet. It's still a `Character`, so it can be used anywhere.
 *
 * Its JSON is the same one that 2D characters use, but with "model3D" instead of "image" (check `ModelData`).
 * It can load 2D characters as well, in case that it gets changed to one.
 */
class Character3D extends Character
{
	// Don't give these a value here, the character gets loaded before that would happen
	#if cpp
	public var actor(default, null):ModelActor;
	public var modelData(default, null):ModelData;
	#end
	var pendingTime:Float;
	var tintAmount:Float;

	/** The one that does the "-alt" animations, check `PartnerData` **/
	public var partner(default, null):Character3D;
	static var loadingPartner:Bool = false;
	/** Notes of the partner shouldn't make this one sing for longer **/
	var ownHoldTimer:Null<Float>;
	var lastBeat:Int;

	/** Degrees that are added to where the character is looking **/
	public var turn:Float;

	/** Degrees that the camera of a 3D stage has turned **/
	public var stageYaw:Float;
	public var stagePitch:Float;

	/** From 0 to 1, everything but the eyes gets dark. Used by stages. **/
	public var darkness:Float;

	/** Shows it like on a pixel stage. Used by the Character Editor. **/
	public var pixelPreview:Bool;
	/** Draws the last image again instead of moving the model, for things that draw a character more than once **/
	public static var sameFrame:Bool = false;

	/** Use this instead of `new Character`, it chooses the right class for that character **/
	public static function create(x:Float, y:Float, ?character:String = 'bf', ?isPlayer:Bool = false):Character
	{
		#if cpp
		if (isModel(character)) return new Character3D(x, y, character, isPlayer);
		#end
		return new Character(x, y, character, isPlayer);
	}

	/** If this character is using a 3D model right now **/
	public static function is3D(char:FlxSprite):Bool
	{
		#if cpp
		return Std.isOfType(char, Character3D) && cast(char, Character3D).actor != null;
		#else
		return false;
		#end
	}

	public static function isModel(character:String):Bool
	{
		try
		{
			var path:String = Paths.getPath('characters/$character.json', TEXT);
			if (!NativeFileSystem.exists(path)) return false;
			var content:String = NativeFileSystem.getContent(path);
			return content.contains('"model3D"') && Json.parse(content).model3D != null;
		}
		catch (e:Dynamic) {}
		return false;
	}

	#if cpp
	override function loadCharacterFile(json:Dynamic)
	{
		disposeModel();
		if (json.model3D == null)
		{
			super.loadCharacterFile(json);
			return;
		}

		modelData = json.model3D;
		actor = ModelActor.load(modelData, ClientPrefs.data.antialiasing);
		if (actor != null) bodies.push(this);
		if (actor == null)
		{
			missingCharacter = true;
			missingText = new FlxText(0, 0, 300, 'ERROR:\n${modelData.file}', 16);
			missingText.alignment = CENTER;
		}

		if (modelData.partner != null && !loadingPartner) // Partners can't have their own ones
		{
			loadingPartner = true;
			partner = new Character3D(0, 0, modelData.partner.character, isPlayer);
			loadingPartner = false;
		}

		// So the JSON only needs to have the model
		json.image = modelData.file;
		if (json.scale == null) json.scale = 1;
		if (json.sing_duration == null) json.sing_duration = 4;
		if (json.healthicon == null) json.healthicon = 'face';
		if (json.position == null) json.position = [0, 0];
		if (json.camera_position == null) json.camera_position = [0, 0];
		if ((json.animations == null || json.animations.length < 1) && actor != null) json.animations = actor.defaultAnimations();
		super.loadCharacterFile(json);
		updatePixels();
		if (actor != null) updateHitbox(); // The image is a lot bigger than the body, and the camera uses this size
	}

	function updatePixels()
	{
		if (actor == null) return;

		var pixelated:Bool = pixelPreview;
		if (Std.isOfType(FlxG.state, states.editors.StageEditorState))
		{
			var ui:String = @:privateAccess cast(FlxG.state, states.editors.StageEditorState).stageJson?.stageUI;
			pixelated = ui != null && (ui == 'pixel' || ui.endsWith('-pixel'));
		}
		else if (!Std.isOfType(FlxG.state, states.editors.CharacterEditorState)) pixelated = PlayState.isPixelStage;
		// Not the current scale, the blocks would change their size with tweens
		actor.setPixelated(pixelated, jsonScale);
	}

	override function loadCharacterImage(image:String)
	{
		if (modelData == null) super.loadCharacterImage(image);
		else if (actor != null) frames = actor.graphic.imageFrame;
		else makeGraphic(1, 1, FlxColor.TRANSPARENT);
	}

	override public function addCharacterAnimation(name:String, source:String, fps:Float, loop:Bool, indices:Array<Int>)
	{
		if (modelData == null)
		{
			super.addCharacterAnimation(name, source, fps, loop, indices);
			return;
		}

		var length:Int = actor != null ? actor.addAnimation(name, source) : 0;
		if (length < 1)
		{
			trace('Animation "$source" of "$curCharacter" was not found!');
			length = 1;
		}
		// The sprite only has one frame, but this way everything else can use these like normal animations
		animation.add(name, [for (_ in 0...length) 0], fps, loop);
	}

	static final IDLES:Array<String> = ['idle', 'danceLeft', 'danceRight'];

	/**
	 * Adds every animation of a set that this character doesn't have, and changes its idle to the one of the set.
	 * With a suffix, it uses the ones that end with it. Returns `false` if this model can't use them.
	 */
	public function addSetAnimations(name:String, suffix:String = ''):Bool
	{
		if (actor == null || !actor.animator.rig.isHumanoid) return false;
		var set:AnimationSet3D = AnimationSet3D.open(name);
		if (set == null) return false;

		// Characters that were made for this set only need to change the side that they're looking at
		var own:Array<String> = modelData.animation_set == name ? [for (anim in animationsArray) if (anim.name == anim.anim || anim.name == anim.anim + '-mirrored') anim.anim] : [];
		for (clip in set.names)
		{
			if (own.contains(clip)) actor.addFromSet(clip, set, clip + suffix);
			if (clip == 'idle' || clip.endsWith('-mirrored') || hasAnimation(clip)) continue;
			var length:Int = actor.addFromSet(clip, set, clip + suffix);
			if (length < 1) continue;
			animation.add(clip, [for (_ in 0...length) 0], ModelActor.FPS, set.get(clip).loop);
			addOffset(clip, 0, 0);
		}
		if (set.get('idle') != null)
			for (idle in IDLES) if (hasAnimation(idle)) actor.addFromSet(idle, set, 'idle' + suffix);
		return true;
	}

	/** Less than 1 is slow motion, for the animations and the physics **/
	public var speed(default, set):Float = 1;
	function set_speed(value:Float):Float
	{
		animation.timeScale = value;
		if (actor != null) actor.speed = value;
		return speed = value;
	}

	/** For the rest of a held note: keeps going with an animation instead of starting it again. Returns `false` if it isn't playing. **/
	public function holdAnim(name:String):Bool
	{
		if (isPartnerAnim(name))
		{
			if (!partner.holdAnim(name.substr(0, name.length - ALT.length))) return false;
			partner.holdTimer = 0;
			ownHoldTimer = holdTimer;
			return true;
		}
		if (actor == null || getAnimationName() != name) return false;
		actor.animator.keepMouthOpen();
		return true;
	}

	/** Turns the head to the camera, from 0 to 1. `null` is the amount of the JSON of the character. **/
	public function lookAtCamera(amount:Null<Float>, seconds:Float = 0)
	{
		partner?.lookAtCamera(amount, seconds);
		if (actor == null) return;

		var rig = actor.animator.rig;
		var target:Float = amount != null ? amount : (modelData.look_at_camera != null ? modelData.look_at_camera : 0);
		FlxTween.cancelTweensOf(rig);
		if (seconds > 0) FlxTween.tween(rig, {lookAmount: target}, seconds, {ease: FlxEase.quadOut});
		else rig.lookAmount = target;
	}

	/** Tails, hair, etc. can't go below this position of the stage, `null` removes it **/
	public function setFloor(y:Null<Float>)
	{
		if (actor == null) return;
		var rig = actor.animator.rig;
		rig.physics.floor = y == null ? null : (this.y + height - y) / (actor.view.pixelsPerMeter * Math.abs(scale.y)) + rig.height * 0.03;
	}

	/** Makes an animation look like another one that this character has **/
	public function replaceAnimation(name:String, by:String, loop:Bool = false)
	{
		var length:Int = actor != null && hasAnimation(by) ? actor.copyAnimation(name, by) : 0;
		if (length < 1) return;
		animation.add(name, [for (_ in 0...length) 0], ModelActor.FPS, loop);
		addOffset(name, 0, 0);
	}

	/** After `addSetAnimations` **/
	public function restoreIdle()
	{
		if (actor != null)
			for (anim in animationsArray) if (IDLES.contains(anim.anim)) actor.addAnimation(anim.anim, anim.name);
	}

	/** Used by the Character Editor **/
	public function reloadModel()
	{
		if (modelData == null) return;

		var anims:Array<AnimArray> = animationsArray;
		modelData.file = imageFile;
		disposeActor();
		actor = ModelActor.load(modelData, ClientPrefs.data.antialiasing);
		if (actor != null) bodies.push(this);
		loadCharacterImage(imageFile);
		for (anim in anims) addCharacterAnimation(anim.anim, anim.name, anim.fps, anim.loop, anim.indices);
		updateHitbox();
	}

	override public function playAnim(AnimName:String, Force:Bool = false, Reversed:Bool = false, Frame:Int = 0):Void
	{
		if (partner != null)
		{
			var isIdle:Bool = AnimName.startsWith('idle') || AnimName.startsWith('dance');
			if (isPartnerAnim(AnimName))
			{
				ownHoldTimer = holdTimer;
				partner.playAnim(AnimName.substr(0, AnimName.length - ALT.length), Force, Reversed, Frame);
				partner.holdTimer = 0;
				return;
			}
			ownHoldTimer = null;
			if (isIdle) partnerDance();
			else if (!AnimName.startsWith('sing') && partner.hasAnimation(AnimName)) // Both do things like "hey"
			{
				partner.playAnim(AnimName, Force, Reversed, Frame);
				partner.specialAnim = !AnimName.toLowerCase().contains('death');
			}
		}

		var starts:Bool = Force || isAnimationNull() || animation.curAnim.name != AnimName || animation.curAnim.finished;
		super.playAnim(AnimName, Force, Reversed, Frame);
		if (actor != null && starts) actor.startAnimation(AnimName, flipX);
	}

	static inline final ALT:String = '-alt';

	function isPartnerAnim(name:String):Bool
		return partner != null && name.endsWith(ALT) && !name.startsWith('idle') && !name.startsWith('dance') && partner.hasAnimation(name.substr(0, name.length - ALT.length));

	override public function hasAnimation(anim:String):Bool
		return super.hasAnimation(anim) || isPartnerAnim(anim);

	function partnerDance()
	{
		var name:String = partner.getAnimationName();
		if (name == null || !name.startsWith('sing')) partner.dance();
	}

	function updatePartner(elapsed:Float)
	{
		partner.debugMode = debugMode;
		placePartner();
		partner.update(elapsed);

		// This one only gets told to dance when it isn't singing
		var beat:Int = Math.floor(Conductor.getBeat(Conductor.songPosition));
		if (beat != lastBeat)
		{
			lastBeat = beat;
			var name:String = getAnimationName();
			if (name != null && name.startsWith('sing') && beat % partner.danceEveryNumBeats == 0) partnerDance();
		}
	}

	function placePartner()
	{
		var position:Array<Float> = modelData.partner.position;
		var size:Float = jsonScale != 0 ? scale.x / jsonScale : 1;
		partner.setPosition(x + (position != null ? position[0] : 300) * size, y + (position != null && position.length > 1 ? position[1] : 0) * size);
		partner.scale.set(partner.jsonScale * size, partner.jsonScale * size);
	}

	function drawPartner()
	{
		placePartner();
		partner.scrollFactor.copyFrom(scrollFactor);
		@:privateAccess partner._cameras = _cameras;
		partner.flipX = flipX;
		partner.alpha = alpha;
		partner.color = color;
		partner.shader = shader;
		partner.blend = blend;
		partner.turn = turn;
		partner.stageYaw = stageYaw;
		partner.stagePitch = stagePitch;
		partner.darkness = darkness;
		partner.pixelPreview = pixelPreview;
		partner.draw();
	}

	override public function updateHitbox():Void
	{
		if (actor == null)
		{
			super.updateHitbox();
			return;
		}
		width = Math.abs(scale.x) * actor.bodyWidth;
		height = Math.abs(scale.y) * actor.bodyHeight;
		offset.set(-0.5 * (width - actor.bodyWidth), -0.5 * (height - actor.bodyHeight));
		origin.set(actor.marginX + actor.bodyWidth / 2, actor.marginY + actor.bodyHeight / 2);
	}

	override public function getGraphicMidpoint(?point:FlxPoint):FlxPoint
	{
		if (actor == null) return super.getGraphicMidpoint(point);
		if (point == null) point = FlxPoint.get();
		return point.set(x + width / 2, y + height / 2);
	}

	override function update(elapsed:Float)
	{
		if (ownHoldTimer != null) holdTimer = ownHoldTimer;
		ownHoldTimer = null;
		super.update(elapsed);
		pendingTime += elapsed * speed;
		// 3D stages move the characters while they're drawn
		homeX = x + width / 2;
		homeY = y + height;
		if (partner != null) updatePartner(elapsed);
	}

	override public function draw()
	{
		if (actor == null || alpha < 0.001 || !visible) // Characters that weren't changed to yet are almost invisible
		{
			if (actor == null) super.draw();
			return;
		}

		var inFront:Bool = partner != null && modelData.partner.in_front == true;
		if (partner != null && !inFront) drawPartner();
		if (!sameFrame) moveModel();

		// The model turns around by itself, so the image shouldn't be flipped
		var lastFlip:Bool = flipX;
		var lastAntialiasing:Bool = antialiasing;
		flipX = false;
		if (actor.view.pixelSize > 0) antialiasing = false;
		offset.add(actor.marginX, actor.marginY);
		super.draw();
		offset.subtract(actor.marginX, actor.marginY);
		flipX = lastFlip;
		antialiasing = lastAntialiasing;
		if (inFront) drawPartner();
	}

	/** Every character with a model, so they can push the tails, wings, etc. of each other **/
	static var bodies:Array<Character3D> = [];
	static inline final GF_DEPTH:Float = -1.2;
	/** Where the feet are, without what a 3D stage does **/
	var homeX:Float;
	var homeY:Float;
	var lastDrawn:Int;
	/** The yaw on the stage, without the camera **/
	var bodyYaw:Float;

	function collide()
	{
		var physics = actor.animator.rig.physics;
		physics.clearColliders();
		lastDrawn = FlxG.game.ticks;
		var size:Float = actor.view.pixelsPerMeter * scale.x;
		if (!(size > 0) || Math.isNaN(homeX)) return;

		for (other in bodies)
		{
			if (other == this || other.actor == null || Math.isNaN(other.homeX) || lastDrawn - other.lastDrawn > 200) continue;
			if (Math.abs(other.homeX - homeX) > (height + other.height) * 0.9) continue;

			var otherSize:Float = other.actor.view.pixelsPerMeter * other.scale.x;
			var ratio:Float = otherSize / size;
			var turned:Quat = Quat.euler(0, other.bodyYaw, 0);
			var back:Quat = Quat.euler(0, -bodyYaw, 0);
			var move:Vec = new Vec((other.homeX - homeX) / size, (homeY - other.homeY) / size + other.seatLift() * ratio - seatLift(), other.stageDepth() - stageDepth());
			var rig = other.actor.animator.rig;
			for (shape in rig.body)
				physics.addCollider(
					back.rotate(turned.rotate(rig.physics.positions[shape.from]).scale(ratio).add(move)),
					back.rotate(turned.rotate(rig.physics.positions[shape.to]).scale(ratio).add(move)),
					shape.size * ratio
				);
		}
	}

	inline function seatLift():Float
		return @:privateAccess actor.view.seatHeight;

	/** GF is behind the others, even if stages don't show it **/
	function stageDepth():Float
		return PlayState.instance != null && PlayState.instance.gf == this ? GF_DEPTH : 0;

	function moveModel()
	{
		updatePixels();
		var angle:Float = modelData.angle != null ? modelData.angle : 35;
		bodyYaw = (flipX ? -angle : angle) + (modelData.rotation != null ? modelData.rotation : 0) + turn;
		actor.view.yaw = bodyYaw + stageYaw;
		collide();
		actor.view.seatYaw = stageYaw;
		actor.view.cameraPitch = (modelData.camera_pitch != null ? modelData.camera_pitch : 4) + stagePitch;

		var isMiss:Bool = _lastPlayedAnimation != null && _lastPlayedAnimation.endsWith('miss');
		tintAmount += ((isMiss ? 0.65 : 0) - tintAmount) * Math.min(1, pendingTime * 25);
		actor.view.tint = [0.5, 0.45, 0.95, tintAmount];

		actor.view.darkness = darkness;

		actor.update(this, pendingTime);
		pendingTime = 0;
	}

	function disposeActor()
	{
		bodies.remove(this);
		if (actor != null) actor.dispose();
		actor = null;
	}

	function disposeModel()
	{
		disposeActor();
		if (partner != null) partner.destroy();
		partner = null;
		ownHoldTimer = null;
		modelData = null;
		pendingTime = tintAmount = 0;
		homeX = homeY = Math.NaN;
		if (Math.isNaN(turn)) turn = 0;
		if (Math.isNaN(darkness)) darkness = 0;
		if (Math.isNaN(stageYaw)) stageYaw = stagePitch = 0;
	}

	override public function destroy()
	{
		disposeModel();
		super.destroy();
	}
	#end
}
