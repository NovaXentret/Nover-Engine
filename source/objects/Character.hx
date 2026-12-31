package objects;

import backend.animation.PsychAnimationController;

import flixel.util.FlxSort;

import openfl.utils.AssetType;
import openfl.utils.Assets;
import haxe.Json;

import backend.Song;
import mikolka.stages.objects.TankmenBG;

typedef CharacterFile = {
	var animations:Array<AnimArray>;
	var image:String;
	var scale:Float;
	var sing_duration:Float;
	var healthicon:String;

	var position:Array<Float>;
	var camera_position:Array<Float>;

	var flip_x:Bool;
	var no_antialiasing:Bool;
	var healthbar_colors:Array<Int>;
	var vocals_file:String;
	@:optional var _editor_isPlayer:Null<Bool>;

	@:optional var noteColors:NoteColors;
	@:optional var altNoteColors:NoteColors;
	@:optional var hasAltColors:Null<Bool>;
	@:optional var disableNoteRGB:Null<Bool>;

	// Texture paths, relative to "images/"
	@:optional var noteSkin:String;
	@:optional var strumSkin:String; // Strum Covers (Hold Splashes)
	@:optional var splashSkin:String;
	// Setting these to false ignores the texture, leaving them out doesn't
	@:optional var useNoteSkin:Null<Bool>;
	@:optional var useStrumSkin:Null<Bool>;
	@:optional var useSplashSkin:Null<Bool>;

	// Used by the "Char Based" health bar. Only the first one is needed, check novasthings.objects.ImageBar
	@:optional var healthBar:String;
	@:optional var healthBarLibrary:String;
	@:optional var healthBarOverlay:String;
	@:optional var animatedHealthBar:Null<Bool>;
	@:optional var healthBarAnimation:String;
	@:optional var animatedHealthBarOverlay:Null<Bool>;
	@:optional var healthBarOverlayAnimation:String;
}

/** Each direction holds [inner, middle, outer] colors **/
typedef NoteColors = {
	var left:Array<FlxColor>;
	var down:Array<FlxColor>;
	var up:Array<FlxColor>;
	var right:Array<FlxColor>;
}

typedef AnimArray = {
	var anim:String;
	var name:String;
	var fps:Int;
	var loop:Bool;
	var indices:Array<Int>;
	var offsets:Array<Int>;
}

class Character extends FlxSprite
{
	/**
	 * In case a character is missing, it will use this on its place
	**/
	public static final DEFAULT_CHARACTER:String = 'bf';

	public var animOffsets:Map<String, Array<Dynamic>>;
	public var debugMode:Bool = false;
	public var extraData:Map<String, Dynamic> = new Map<String, Dynamic>();

	public var isPlayer:Bool = false;
	public var curCharacter:String = DEFAULT_CHARACTER;

	public var holdTimer:Float = 0;
	public var heyTimer:Float = 0;
	public var specialAnim:Bool = false;
	public var stunned:Bool = false;
	public var singDuration:Float = 4; //Multiplier of how long a character holds the sing pose
	public var idleSuffix:String = '';
	public var danceIdle:Bool = false; //Character use "danceLeft" and "danceRight" instead of "idle"
	public var skipDance:Bool = false;

	public var healthIcon:String = 'face';
	public var animationsArray:Array<AnimArray> = [];

	public var positionArray:Array<Float> = [0, 0];
	public var cameraPosition:Array<Float> = [0, 0];
	public var healthColorArray:Array<Int> = [255, 0, 0];

	public var missingCharacter:Bool = false;
	public var missingText:FlxText;
	public var hasMissAnimations:Bool = false;
	public var vocalsFile:String = '';

	/** `null` means that this character uses the colors from the player's settings **/
	/** The health bar fields of the JSON, only the ones that it has **/
	public var healthBarData:Dynamic = null;

	public var noteColors:NoteColors = null;
	/** Used by "-alt" notes, if `hasAltColors` is on **/
	public var altNoteColors:NoteColors = null;
	public var hasAltColors:Bool = false;
	public var disableNoteRGB:Bool = false;

	/** Textures relative to "images/", empty means that the player's own are used **/
	public var noteSkin:String = '';
	public var strumSkin:String = '';
	public var splashSkin:String = '';

	//Used on Character Editor
	public var imageFile:String = '';
	public var jsonScale:Float = 1;
	public var noAntialiasing:Bool = false;
	public var originalFlipX:Bool = false;
	public var editorIsPlayer:Null<Bool> = null;

	public function new(x:Float, y:Float, ?character:String = 'bf', ?isPlayer:Bool = false)
	{
		super(x, y);

		animation = new PsychAnimationController(this);

		animOffsets = new Map<String, Array<Dynamic>>();
		this.isPlayer = isPlayer;
		changeCharacter(character);
		
		switch(curCharacter)
		{
			case 'pico-blazin', 'darnell-blazin':
				skipDance = true;
		}
	}

	public function changeCharacter(character:String)
	{
		animationsArray = [];
		animOffsets = [];
		curCharacter = character;
		var characterPath:String = 'characters/$character.json';

		var path:String = Paths.getPath(characterPath, TEXT);
		if (!NativeFileSystem.exists(path))
		{
			path = Paths.getSharedPath('characters/' + DEFAULT_CHARACTER + '.json'); //If a character couldn't be found, change him to BF just to prevent a crash
			missingCharacter = true;
			missingText = new FlxText(0, 0, 300, 'ERROR:\n$character.json', 16);
			missingText.alignment = CENTER;
		}

		try
		{
			loadCharacterFile(Json.parse(NativeFileSystem.getContent(path)));
		}
		catch(e:Dynamic)
		{
			trace('Error loading character file of "$character": $e');
		}

		skipDance = false;
		hasMissAnimations = hasAnimation('singLEFTmiss') || hasAnimation('singDOWNmiss') || hasAnimation('singUPmiss') || hasAnimation('singRIGHTmiss');
		recalculateDanceIdle();
		dance();
	}

	/** Loads the spritesheet or atlas, without its animations **/
	function loadCharacterImage(image:String)
	{
		isAnimateAtlas = false;

		#if flxanimate
		var animToFind:String = Paths.getPath('images/' + image + '/Animation.json', TEXT);
		if (NativeFileSystem.exists(animToFind))
			isAnimateAtlas = true;
		#end

		scale.set(1, 1);
		updateHitbox();

		if(!isAnimateAtlas)
		{
			frames = Paths.getMultiAtlas(image.split(','));
		}
		#if flxanimate
		else
		{
			atlas = new FlxAnimate();
			atlas.showPivot = false;
			try
			{
				Paths.loadAnimateAtlas(atlas, image);
			}
			catch(e:haxe.Exception)
			{
				FlxG.log.warn('Could not load atlas ${image}: $e');
				trace(e.stack);
			}
		}
		#end
	}

	public function loadCharacterFile(json:Dynamic)
	{
		loadCharacterImage(json.image);

		imageFile = json.image;
		jsonScale = json.scale;
		if(json.scale != 1) {
			scale.set(jsonScale, jsonScale);
			updateHitbox();
		}

		// positioning
		positionArray = json.position;
		cameraPosition = json.camera_position;

		// data
		healthIcon = json.healthicon;
		singDuration = json.sing_duration;
		flipX = (json.flip_x != isPlayer);
		healthColorArray = (json.healthbar_colors != null && json.healthbar_colors.length > 2) ? json.healthbar_colors : [161, 161, 161];
		vocalsFile = json.vocals_file != null ? json.vocals_file : '';
		originalFlipX = (json.flip_x == true);
		editorIsPlayer = json._editor_isPlayer;

		healthBarData = {};
		for (field in ['healthBar', 'healthBarLibrary', 'healthBarOverlay', 'animatedHealthBar', 'healthBarAnimation', 'animatedHealthBarOverlay', 'healthBarOverlayAnimation'])
			if (Reflect.field(json, field) != null) Reflect.setField(healthBarData, field, Reflect.field(json, field));

		// note colors
		noteColors = parseNoteColors(json.noteColors);
		altNoteColors = parseNoteColors(json.altNoteColors);
		hasAltColors = (json.hasAltColors == true);
		disableNoteRGB = (json.disableNoteRGB == true);

		// note textures
		noteSkin = (json.useNoteSkin != false) ? cleanTexturePath(json.noteSkin) : '';
		strumSkin = (json.useStrumSkin != false) ? cleanTexturePath(json.strumSkin) : '';
		splashSkin = (json.useSplashSkin != false) ? cleanTexturePath(json.splashSkin) : '';

		// antialiasing
		noAntialiasing = (json.no_antialiasing == true);
		antialiasing = ClientPrefs.data.antialiasing ? !noAntialiasing : false;

		// animations
		animationsArray = json.animations;
		if(animationsArray != null && animationsArray.length > 0) {
			for (anim in animationsArray) {
				var animAnim:String = '' + anim.anim;
				var animName:String = '' + anim.name;
				var animFps:Int = anim.fps;
				var animLoop:Bool = !!anim.loop; //Bruh
				var animIndices:Array<Int> = anim.indices;

				addCharacterAnimation(animAnim, animName, animFps, animLoop, animIndices);

				if(anim.offsets != null && anim.offsets.length > 1) addOffset(anim.anim, anim.offsets[0], anim.offsets[1]);
				else addOffset(anim.anim, 0, 0);
			}
		}
		#if flxanimate
		if(isAnimateAtlas) copyAtlasValues();
		#end
		//trace('Loaded file to character ' + curCharacter);
	}

	public function addCharacterAnimation(name:String, source:String, fps:Float, loop:Bool, indices:Array<Int>)
	{
		if(!isAnimateAtlas)
		{
			if(indices != null && indices.length > 0)
				animation.addByIndices(name, source, indices, "", fps, loop);
			else
				animation.addByPrefix(name, source, fps, loop);
		}
		#if flxanimate
		else
		{
			if(indices != null && indices.length > 0)
				atlas.anim.addBySymbolIndices(name, source, indices, fps, loop);
			else if (atlas.anim.symbolDictionary.exists(source)) //? Allow us to use labels please
				atlas.anim.addBySymbol(name, source, fps, loop);
			else //? Allow us to use labels please
				atlas.anim.addByFrameLabel(name, source, fps, loop);
		}
		#end
	}

	/** Turns things like "images\\folder\\file.png" into "folder/file" **/
	public static function cleanTexturePath(path:String):String
	{
		if(path == null) return '';

		path = path.trim().replace('\\', '/');
		if(path.toLowerCase().endsWith('.png') || path.toLowerCase().endsWith('.xml')) path = path.substr(0, path.length - 4);
		// Pixel notes are looked up automatically
		for (prefix in ['images/', 'pixelUI/'])
			if(path.startsWith(prefix)) path = path.substr(prefix.length);
		return path;
	}

	/**
	 * If true, the notes should be drawn exactly like they are on their texture.
	 * When the texture has no version for this stage the player's notes are used instead, and those need their colors.
	 */
	public function usesRawNotes():Bool
		return disableNoteRGB && (noteSkin.length < 1 || Note.noteSkinExists(noteSkin));

	/** The colors as they come with the engine, not the ones picked by the player **/
	public static function defaultNoteColors(pixel:Bool = false):NoteColors
	{
		var arr:Array<Array<FlxColor>> = pixel ? ClientPrefs.defaultData.arrowRGBPixel : ClientPrefs.defaultData.arrowRGB;
		return {left: arr[0].copy(), down: arr[1].copy(), up: arr[2].copy(), right: arr[3].copy()};
	}

	public static function directionColors(colors:NoteColors, noteData:Int):Array<FlxColor>
	{
		if(colors == null) return null;
		return switch(noteData % 4)
		{
			case 0: colors.left;
			case 1: colors.down;
			case 2: colors.up;
			default: colors.right;
		}
	}

	static function parseNoteColors(raw:Dynamic):NoteColors
	{
		if(raw == null) return null;

		var colors:NoteColors = defaultNoteColors();
		for (i => name in ['left', 'down', 'up', 'right'])
		{
			var values:Array<Dynamic> = Reflect.field(raw, name);
			if(values == null || values.length < 3) continue;

			var target:Array<FlxColor> = directionColors(colors, i);
			for (j in 0...3) target[j] = Std.int(values[j]);
		}
		return colors;
	}

	/** Returns `null` if this character has no custom colors **/
	public function getNoteColors(noteData:Int, isAlt:Bool = false):Array<FlxColor>
	{
		var useAlt:Bool = (isAlt && hasAltColors && altNoteColors != null);
		return directionColors(useAlt ? altNoteColors : noteColors, noteData);
	}

	override function update(elapsed:Float)
	{
		if(isAnimateAtlas) atlas.update(elapsed);

		if(debugMode || (!isAnimateAtlas && animation.curAnim == null) || (isAnimateAtlas && (atlas.anim.curInstance == null || atlas.anim.curSymbol == null)))
		{
			super.update(elapsed);
			return;
		}

		if(heyTimer > 0)
		{
			var rate:Float = (PlayState.instance != null ? PlayState.instance.playbackRate : 1.0);
			heyTimer -= elapsed * rate;
			if(heyTimer <= 0)
			{
				var anim:String = getAnimationName();
				if(specialAnim && (anim == 'hey' || anim == 'cheer'))
				{
					specialAnim = false;
					dance();
				}
				heyTimer = 0;
			}
		}
		else if(specialAnim && isAnimationFinished())
		{
			specialAnim = false;
			dance();
		}
		else if (getAnimationName().endsWith('miss') && isAnimationFinished())
		{
			dance();
			finishAnimation();
		}

		if (getAnimationName().startsWith('sing')) holdTimer += elapsed;
		else if(isPlayer) holdTimer = 0;

		if (!isPlayer && holdTimer >= Conductor.stepCrochet * (0.0011 #if FLX_PITCH / (FlxG.sound.music != null ? FlxG.sound.music.pitch : 1) #end) * singDuration)
		{
			dance();
			holdTimer = 0;
		}

		var name:String = getAnimationName();
		if(isAnimationFinished() && hasAnimation('$name-loop'))
			playAnim('$name-loop');

		super.update(elapsed);
	}

	inline public function isAnimationNull():Bool
	{
		return !isAnimateAtlas ? (animation.curAnim == null) : (atlas.anim.curInstance == null || atlas.anim.curSymbol == null);
	}

	var _lastPlayedAnimation:String;
	inline public function getAnimationName():String
	{
		return _lastPlayedAnimation;
	}

	public function isAnimationFinished():Bool
	{
		if(isAnimationNull()) return false;
		return !isAnimateAtlas ? animation.curAnim.finished : atlas.anim.finished;
	}

	public function finishAnimation():Void
	{
		if(isAnimationNull()) return;

		if(!isAnimateAtlas) animation.curAnim.finish();
		else atlas.anim.curFrame = atlas.anim.length - 1;
	}

	public function hasAnimation(anim:String):Bool
	{
		return animOffsets.exists(anim);
	}

	public var animPaused(get, set):Bool;
	private function get_animPaused():Bool
	{
		if(isAnimationNull()) return false;
		return !isAnimateAtlas ? animation.curAnim.paused : atlas.anim.isPlaying;
	}
	private function set_animPaused(value:Bool):Bool
	{
		if(isAnimationNull()) return value;
		if(!isAnimateAtlas) animation.curAnim.paused = value;
		else
		{
			if(value) atlas.pauseAnimation();
			else atlas.resumeAnimation();
		}

		return value;
	}

	public var danced:Bool = false;

	/**
	 * FOR GF DANCING SHIT
	 */
	public function dance()
	{
		if (!debugMode && !skipDance && !specialAnim)
		{
			if(danceIdle)
			{
				danced = !danced;

				if (danced)
					playAnim('danceRight' + idleSuffix);
				else
					playAnim('danceLeft' + idleSuffix);
			}
			else if(hasAnimation('idle' + idleSuffix))
				playAnim('idle' + idleSuffix);
		}
	}

	public function playAnim(AnimName:String, Force:Bool = false, Reversed:Bool = false, Frame:Int = 0):Void
	{
		specialAnim = false;
		if(!isAnimateAtlas)
		{
			animation?.play(AnimName, Force, Reversed, Frame);
		}
		else
		{
			atlas?.anim?.play(AnimName, Force, Reversed, Frame);
			atlas?.update(0);
		}
		_lastPlayedAnimation = AnimName;

		if (hasAnimation(AnimName))
		{
			var daOffset = animOffsets.get(AnimName);
			offset.set(daOffset[0], daOffset[1]);
		}
		//else offset.set(0, 0);

		if (curCharacter.startsWith('gf-') || curCharacter == 'gf')
		{
			if (AnimName == 'singLEFT')
				danced = true;

			else if (AnimName == 'singRIGHT')
				danced = false;

			if (AnimName == 'singUP' || AnimName == 'singDOWN')
				danced = !danced;
		}
	}

	function sortAnims(Obj1:Array<Dynamic>, Obj2:Array<Dynamic>):Int
	{
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1[0], Obj2[0]);
	}

	public var danceEveryNumBeats:Int = 2;
	private var settingCharacterUp:Bool = true;
	public function recalculateDanceIdle() {
		var lastDanceIdle:Bool = danceIdle;
		danceIdle = (hasAnimation('danceLeft' + idleSuffix) && hasAnimation('danceRight' + idleSuffix));

		if(settingCharacterUp)
		{
			danceEveryNumBeats = (danceIdle ? 1 : 2);
		}
		else if(lastDanceIdle != danceIdle)
		{
			var calc:Float = danceEveryNumBeats;
			if(danceIdle)
				calc /= 2;
			else
				calc *= 2;

			danceEveryNumBeats = Math.round(Math.max(calc, 1));
		}
		settingCharacterUp = false;
	}

	public function addOffset(name:String, x:Float = 0, y:Float = 0)
	{
		animOffsets[name] = [x, y];
	}

	public function quickAnimAdd(name:String, anim:String)
	{
		animation.addByPrefix(name, anim, 24, false);
	}

	// Atlas support
	// special thanks ne_eo for the references, you're the goat!!
	@:allow(states.editors.CharacterEditorState)
	public var isAnimateAtlas(default, null):Bool = false;
	#if flxanimate
	public var atlas:FlxAnimate;
	public override function draw()
	{
		#if cpp
		ModelStage.drawSlanted(this, drawCharacter);
		#else
		drawCharacter();
		#end
	}

	function drawCharacter()
	{
		var lastAlpha:Float = alpha;
		var lastColor:FlxColor = color;
		if(missingCharacter)
		{
			alpha *= 0.6;
			color = FlxColor.BLACK;
		}

		if(isAnimateAtlas)
		{
			if(atlas.anim.curInstance != null)
			{
				copyAtlasValues();
				atlas.draw();
				alpha = lastAlpha;
				color = lastColor;
				if(missingCharacter && visible)
				{
					missingText.x = getMidpoint().x - 150;
					missingText.y = getMidpoint().y - 10;
					missingText.draw();
				}
			}
			return;
		}
		super.draw();
		if(missingCharacter && visible)
		{
			alpha = lastAlpha;
			color = lastColor;
			missingText.x = getMidpoint().x - 150;
			missingText.y = getMidpoint().y - 10;
			missingText.draw();
		}
	}

	public function copyAtlasValues()
	{
		@:privateAccess
		{
			atlas.cameras = cameras;
			atlas.scrollFactor = scrollFactor;
			atlas.scale = scale;
			atlas.offset = offset;
			atlas.origin = origin;
			atlas.x = x;
			atlas.y = y;
			atlas.angle = angle;
			atlas.alpha = alpha;
			atlas.visible = visible;
			atlas.flipX = flipX;
			atlas.flipY = flipY;
			atlas.shader = shader;
			atlas.antialiasing = antialiasing;
			atlas.colorTransform = colorTransform;
			atlas.color = color;
		}
	}

	public override function destroy()
	{
		atlas = FlxDestroyUtil.destroy(atlas);
		super.destroy();
	}
	#end
}
