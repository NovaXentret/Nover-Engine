package objects;

class SustainSplash extends FlxSprite
{
	public static var startCrochet:Float;
	public static var frameRate:Int;

	public var strumNote:StrumNote;

	var timer:FlxTimer;

	public function new():Void
	{
		super();

		x = -50000;

		loadCover(null, 0);
	}

	var loadedCover:String;
	/** The texture has separate animations for each direction, like "purpleCover" and "purpleCoverEnd" **/
	var isDirectional:Bool = false;
	var holdOffset:Array<Float> = [-25, -5];
	var endOffset:Array<Float> = [-65, -40];

	/** Loads the texture of a character, or the one from the player's settings if it's `null` **/
	function loadCover(skin:String, direction:Int)
	{
		var path:String = skin != null ? skin : 'holdCovers/holdCover-' + ClientPrefs.data.holdSkin;
		var color:String = Note.colArray[direction % Note.colArray.length];
		var key:String = '$path|$color';
		if (loadedCover == key)
			return;
		loadedCover = key;

		frames = Paths.getSparrowAtlas(path);
		isDirectional = false;
		for (frame in frames.frames)
			if (frame.name != null && frame.name.startsWith(color + 'Cover'))
			{
				isDirectional = true;
				break;
			}

		var prefix:String = isDirectional ? color + 'Cover' : 'holdCover';
		animation.addByPrefix('hold', prefix + '0', 24, true);
		animation.addByPrefix('end', prefix + 'End0', 24, false);
		if(!animation.getNameList().contains("hold")) trace('Hold splash "$path" is missing \'hold\' anim!');

		if (isDirectional)
			loadOffsets(path);
	}

	/** Reads a .txt next to the texture, with lines like "hold:10,18" and "end:-60,-35" **/
	function loadOffsets(path:String)
	{
		holdOffset = [-25, -5];
		endOffset = [-65, -40];
		if (!Paths.fileExists('images/$path.txt', TEXT))
			return;

		for (line in CoolUtil.listFromString(Paths.getTextFromFile('images/$path.txt')))
		{
			var split:Array<String> = line.split(':');
			if (split.length < 2)
				continue;

			var values:Array<Float> = [for (value in split[1].split(',')) Std.parseFloat(value.trim())];
			if (values.length < 2 || Math.isNaN(values[0]) || Math.isNaN(values[1]))
				continue;

			switch (split[0].trim().toLowerCase())
			{
				case 'hold': holdOffset = values;
				case 'end': endOffset = values;
			}
		}
	}

	override function update(elapsed)
	{
		super.update(elapsed);

		if (strumNote != null)
		{
			setPosition(strumNote.x, strumNote.y);
			visible = strumNote.visible;
			alpha = ClientPrefs.data.holdSplashAlpha - (1 - strumNote.alpha);

			if (animation.curAnim?.name == "hold" && strumNote.animation.curAnim?.name == "static")
			{
				x = -50000;
				kill();
			}
		}
	}

	public function setupSusSplash(strum:StrumNote, daNote:Note, ?playbackRate:Float = 1):Void
	{
		final lengthToGet:Int = !daNote.isSustainNote ? daNote.tail.length : daNote.parent.tail.length;
		final timeToGet:Float = !daNote.isSustainNote ? daNote.strumTime : daNote.parent.strumTime;
		final timeThingy:Float = (startCrochet * lengthToGet + (timeToGet - Conductor.songPosition + ClientPrefs.data.ratingOffset)) / playbackRate * .001;

		var tailEnd:Note = !daNote.isSustainNote ? daNote.tail[daNote.tail.length - 1] : daNote.parent.tail[daNote.parent.tail.length - 1];

		loadCover(daNote.charCoverSkin, daNote.noteData);
		animation.play('hold', true, false, 0);
		if (animation.curAnim != null)
		{
			animation.curAnim.frameRate = frameRate;
			animation.curAnim.looped = true;
		}
		clipRect = isDirectional ? null : new flixel.math.FlxRect(0, !PlayState.isPixelStage ? 0 : -210, frameWidth, frameHeight);

		var isRawCover:Bool = (daNote.charRawTextures && daNote.charCoverSkin != null);
		if (!isRawCover && daNote.shader == null && daNote.charDisabledRGB)
		{
			// The note has its colors painted in, but this cover doesn't
			var coverShader = new objects.NoteSplash.PixelSplashShaderRef();
			coverShader.copyValues(daNote.charColors != null ? Note.getCharacterPalette(daNote.charColors) : Note.initializeGlobalRGBShader(daNote.noteData));
			shader = coverShader.shader;
		}
		else if (!isRawCover && daNote.shader != null)
		{
			shader = new objects.NoteSplash.PixelSplashShaderRef().shader;
			shader.data.r.value = daNote.shader.data.r.value;
			shader.data.g.value = daNote.shader.data.g.value;
			shader.data.b.value = daNote.shader.data.b.value;
			shader.data.mult.value = daNote.shader.data.mult.value;
		}
		else shader = null; // This splash is recycled, don't keep the last note's colors

		strumNote = strum;
		alpha = ClientPrefs.data.holdSplashAlpha - (1 - strumNote.alpha);
		if (isDirectional)
			offset.set(-holdOffset[0], -holdOffset[1]);
		else
			offset.set(PlayState.isPixelStage ? 112.5 : 106.25, 100);

		if (timer != null)
			timer.cancel();

		if (!daNote.hitByOpponent && ClientPrefs.data.holdSplashAlpha != 0)
			timer = new FlxTimer().start(timeThingy, (idk:FlxTimer) ->
			{
				if (!(daNote.isSustainNote ? daNote.parent.noteSplashData.disabled : daNote.noteSplashData.disabled) && animation != null && animation.exists('end'))
				{
					alpha = ClientPrefs.data.holdSplashAlpha - (1 - strumNote.alpha);
					if (isDirectional)
						offset.set(-endOffset[0], -endOffset[1]);
					animation.play('end', true, false, 0);
					if (animation.curAnim != null)
					{
						animation.curAnim.looped = false;
						animation.curAnim.frameRate = 24;
					}
					clipRect = null;
					animation.finishCallback = (idkEither:Dynamic) ->
					{
						kill();
					}
					return;
				}
				kill();
			});
	}
}
