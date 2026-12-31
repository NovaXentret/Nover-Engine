package novasthings.objects.effects;

import flixel.FlxBasic;
import flixel.FlxCamera;
import novasthings.shaders.CRT;
import novasthings.shaders.GlitchEffect;
import openfl.filters.BitmapFilter;
import openfl.filters.ShaderFilter;

/**
 * The screen of the evil school stages: an old TV that glitches from time to time.
 * Glitches only happen behind the notes, and they don't cost anything while there aren't any.
 */
class EvilSchoolEffect extends FlxBasic
{
	public var crt:CRT;
	public var hudCrt:CRT;
	public var glitch:GlitchEffect;

	var target:FlxCamera;
	var calm:Array<BitmapFilter>;
	var glitching:Array<BitmapFilter>;
	var untilBurst:Float = 4;
	var burstTime:Float = 0;
	var burstLength:Float = 1;
	var power:Float = 0;

	public function new(camGame:FlxCamera, others:Array<FlxCamera>)
	{
		super();
		crt = new CRT(true);
		// Same curve so everything stays in place, but the notes shouldn't get darker
		hudCrt = new CRT();
		hudCrt.vignette = 0;
		glitch = new GlitchEffect();
		glitch.doTimer = false;

		target = camGame;
		var before:Array<BitmapFilter> = camGame.filters != null ? camGame.filters : [];
		calm = before.concat([new ShaderFilter(crt)]);
		glitching = before.concat([new ShaderFilter(glitch), new ShaderFilter(crt)]);
		camGame.filters = calm;
		for (camera in others)
			camera.filters = (camera.filters != null ? camera.filters : []).concat([new ShaderFilter(hudCrt)]);

		// Not on `update`, that one stops with the pause menu and the game over
		FlxG.signals.postUpdate.add(animate);
	}

	/** Glitches the screen for some seconds **/
	public function burst(length:Float = 0.35, power:Float = 1)
	{
		this.power = power;
		burstTime = burstLength = length;
		glitch.randomizeGlitches();
		target.filters = glitching;
	}

	function animate()
	{
		var elapsed:Float = FlxG.elapsed;
		crt.update(elapsed);
		hudCrt.update(elapsed);

		if (burstTime > 0)
		{
			burstTime -= elapsed;
			glitch.update(elapsed);
			glitch.amount = power * Math.max(0, burstTime / burstLength);
			if (burstTime <= 0) target.filters = calm;
		}
		else if ((untilBurst -= elapsed) <= 0)
		{
			untilBurst = FlxG.random.float(1.5, 6);
			burst(FlxG.random.float(0.15, 0.6), FlxG.random.float(0.5, 1.2));
		}
	}

	override public function destroy()
	{
		FlxG.signals.postUpdate.remove(animate);
		super.destroy();
	}
}
