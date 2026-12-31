package novasthings.objects.effects;

import objects.Character;
import objects.Character3D;

/** Easter egg: 3D opponents do the spooky dance on the stages of the Spooky Kids **/
class SpookyDance
{
	var dancer:Character = null;
	var dancing:Bool = false;

	public function new()
		check();

	/** The opponent could change in the middle of the song **/
	function check()
	{
		var dad:Character = PlayState.instance.dad;
		if (dad == dancer) return;
		dancer = dad;
		dancing = ClientPrefs.data.spookyDance && replaceIdle(dad);
	}

	static function replaceIdle(char:Character):Bool
	{
		#if cpp
		if (!Character3D.is3D(char)) return false;
		var model:Character3D = cast char;
		if (model.modelData.seat != null) return false; // It's sitting down

		var idles:Array<String> = [for (name in ['idle', 'danceLeft', 'danceRight']) if (char.hasAnimation(name)) name];
		if (idles.length < 1 || !model.actor.replaceAnimations(idles, 'spooky', 'idle')) return false;
		char.dance();
		return true;
		#else
		return false;
		#end
	}

	public function beatHit(beat:Int)
	{
		check();
		if (dancing && beat >= 0 && !ClientPrefs.data.spookyDanceFound)
		{
			ClientPrefs.data.spookyDanceFound = true;
			ClientPrefs.saveSettings();
		}
	}
}
