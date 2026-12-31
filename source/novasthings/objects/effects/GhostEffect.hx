package novasthings.objects.effects;

import novasthings.shaders.BlurAndFade;
import objects.Character;
import objects.Note;

/** A copy of the character that slides away in the direction of the note. The "Ghost Effect" notes use it. **/
class GhostEffect
{
	/** If the ghost gets the color of the note **/
	public static var coloredGhost:Bool;
	/** If that color can be the one of the character, instead of always using the colors of the player **/
	public static var arrowColorGhost:Bool;
	public static var tweenTime:Float;
	/** With 0, the ghost shrinks instead **/
	public static var slideDistance:Float;

	public static function reset()
	{
		coloredGhost = arrowColorGhost = true;
		tweenTime = 0.4;
		slideDistance = 90;
	}

	/** It still has to be added behind the character **/
	public static function createGhost(char:Character, note:Note):CharacterCopy
	{
		var ghost:CharacterCopy = new CharacterCopy(char, true);
		var direction:Int = Std.int(Math.abs(note.noteData)) % 4;
		var time:Float = Math.max(0.01, tweenTime) / PlayState.instance.playbackRate;

		if (ClientPrefs.data.shaders && !PlayState.isPixelStage && CharacterCopy.hasFrames(char))
			ghost.copyShader = new BlurAndFade(char, 1.75, 0.15);

		ghost.alpha = 0.9;
		var from:FlxColor = char.color;
		var to:FlxColor = from;
		ghost.color = from;
		if (coloredGhost)
		{
			var colors:Array<FlxColor> = PlayState.isPixelStage ? ClientPrefs.data.arrowRGBPixel[direction] : ClientPrefs.data.arrowRGB[direction];
			to = arrowColorGhost && note.rgbShader != null && note.rgbShader.enabled ? note.rgbShader.r : colors[0];
		}

		var values:Dynamic = {alpha: 0};
		if (slideDistance == 0)
		{
			ghost.size = 1.2;
			values.size = 1;
		}
		else switch (direction)
		{
			case 0: values.x = char.x - slideDistance;
			case 1: values.y = char.y + slideDistance;
			case 2: values.y = char.y - slideDistance;
			default: values.x = char.x + slideDistance;
		}
		FlxTween.tween(ghost, values, time, {
			onUpdate: function(tween:FlxTween) ghost.color = FlxColor.interpolate(from, to, Math.min(1, tween.percent * 2)),
			onComplete: function(_)
			{
				FlxG.state.remove(ghost, true);
				ghost.destroy();
			}
		});
		return ghost;
	}
}
