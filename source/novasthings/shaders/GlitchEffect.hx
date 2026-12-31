package novasthings.shaders;

import flixel.addons.display.FlxRuntimeShader;

/**
 * Every one of its effects can be turned off, and the ones that are on get chosen randomly from time to time.
 * Works on cameras (`camera.filters = [new ShaderFilter(glitch)]`) and on images that don't have more than one frame.
 * Call `update` on every frame.
 */
class GlitchEffect extends FlxRuntimeShader
{
	public var chromatic:Bool = true;
	public var jitter:Bool = true;
	public var wave:Bool = true;
	public var scanlines:Bool = true;
	public var chunkShift:Bool = true;
	public var invert:Bool = false;
	/** Changes the glitches by itself. Otherwise, call `randomizeGlitches`. **/
	public var doTimer:Bool = true;
	/** How strong everything is, 0 doesn't change the image **/
	public var amount(default, set):Float;

	/** Lowest and highest amount of chunks that the image gets split in **/
	public var chunkScaleRange:Array<Float> = [5, 20];
	public var chunkShiftScaleRange:Array<Float> = [2, 20];
	public var chunkInvertScaleRange:Array<Float> = [4, 24];

	var time:Float = 0;
	var untilNext:Float = 0;

	public function new(chromatic:Bool = true, jitter:Bool = true, wave:Bool = true, scanlines:Bool = true, chunkShift:Bool = true, invert:Bool = false, doTimer:Bool = true)
	{
		super(Paths.getTextFromFile('shaders/Glitch.frag'));
		this.chromatic = chromatic;
		this.jitter = jitter;
		this.wave = wave;
		this.scanlines = scanlines;
		this.chunkShift = chunkShift;
		this.invert = invert;
		this.doTimer = doTimer;
		amount = 1;
		update(0);
		randomizeGlitches();
	}

	public function update(elapsed:Float)
	{
		time = (time + elapsed) % 1000;
		setFloat('iTime', time);
		if (doTimer && (untilNext -= elapsed) <= 0) randomizeGlitches();
	}

	public function randomizeGlitches()
	{
		untilNext = FlxG.random.float(0.5, FlxG.random.float(0.5, 5));
		setBool('enableChromatic', chromatic && FlxG.random.bool());
		setBool('enableJitter', jitter && FlxG.random.bool());
		setBool('enableWave', wave && FlxG.random.bool());
		setBool('enableScanlines', scanlines && FlxG.random.bool());
		setBool('enableChunkShift', chunkShift && FlxG.random.bool());
		setBool('enableInvert', invert && FlxG.random.bool());

		setFloat('glitchSeed', FlxG.random.float(0, 100));
		setFloat('chunkScale', FlxG.random.float(chunkScaleRange[0], chunkScaleRange[1]));
		setFloat('chunkShiftScale', FlxG.random.float(chunkShiftScaleRange[0], chunkShiftScaleRange[1]));
		setFloat('chunkInvertScale', FlxG.random.float(chunkInvertScaleRange[0], chunkInvertScaleRange[1]));
	}

	function set_amount(value:Float):Float
	{
		setFloat('uAmount', value);
		return amount = value;
	}
}
