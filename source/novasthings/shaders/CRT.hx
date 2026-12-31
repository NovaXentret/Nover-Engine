package novasthings.shaders;

import flixel.addons.display.FlxRuntimeShader;

/** Makes a camera look like an old TV: `camera.filters = [new ShaderFilter(crt)]`, and call `update` on every frame. **/
class CRT extends FlxRuntimeShader
{
	public var time(default, set):Float = 0;
	/** How round the screen is, 0 is flat **/
	public var curve(default, set):Float;
	/** Darkens the image with a second one that floats behind it **/
	public var creepyCRT(default, set):Float;
	public var scanlines(default, set):Float;
	/** How far apart the red and blue are, more towards the borders. 0.003 is normal. **/
	public var aberration(default, set):Float;
	public var vignette(default, set):Float;
	public var flicker(default, set):Float;

	public function new(isCreepy:Bool = false)
	{
		super(Paths.getTextFromFile('shaders/CRT.frag'));
		time = 0;
		curve = 1;
		creepyCRT = isCreepy ? 1 : 0;
		scanlines = 0.14;
		aberration = isCreepy ? 0.002 : 0.001;
		vignette = isCreepy ? 0.5 : 0.25;
		flicker = ClientPrefs.data.flashing ? 1 : 0;
	}

	public function update(elapsed:Float)
		time = (time + elapsed) % 1000;

	function set_time(value:Float):Float { setFloat('uTime', value); return time = value; }
	function set_curve(value:Float):Float { setFloat('uCurve', value); return curve = value; }
	function set_creepyCRT(value:Float):Float { setFloat('uIsCreepy', value); return creepyCRT = value; }
	function set_scanlines(value:Float):Float { setFloat('uScanlines', value); return scanlines = value; }
	function set_aberration(value:Float):Float { setFloat('uAberration', value); return aberration = value; }
	function set_vignette(value:Float):Float { setFloat('uVignette', value); return vignette = value; }
	function set_flicker(value:Float):Float { setFloat('uFlicker', value); return flicker = value; }
}
