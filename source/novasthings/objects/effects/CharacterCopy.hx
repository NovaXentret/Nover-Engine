package novasthings.objects.effects;

import flixel.graphics.frames.FlxFrame;
import flixel.graphics.frames.FlxFramesCollection;
import flixel.system.FlxAssets.FlxShader;
import objects.Character;
import objects.Character3D;

/**
 * Draws a character again, with its own position, scale, color and alpha.
 * The character isn't loaded twice, so this is fast and works with every kind of character.
 */
class CharacterCopy extends FlxSprite
{
	public var char:Character;
	/** Multiplies the scale of the character **/
	public var size:Float = 1;
	public var copyShader:FlxShader;

	var pose:FlxFrame;
	var poseX:Float;
	var poseY:Float;
	var sheet:FlxFramesCollection;

	/** `keepPose` makes it stay on the current frame. Animate atlases and 3D models always follow the character. **/
	public function new(char:Character, keepPose:Bool = false)
	{
		super(char.x, char.y);
		this.char = char;
		moves = false;
		if (keepPose && hasFrames(char))
		{
			pose = char.frame;
			poseX = char.offset.x;
			poseY = char.offset.y;
			sheet = char.frames;
		}
	}

	/** If its frames can be drawn by themselves, unlike Animate atlases and 3D models **/
	public static function hasFrames(char:Character):Bool
		return !Character3D.is3D(char) && !char.isAnimateAtlas && char.frame != null;

	override public function draw()
	{
		if (alpha <= 0 || !visible || char == null || !char.exists || char.scale == null || !char.visible || char.alpha < 0.001) return;
		if (pose != null && char.frames != sheet) return; // It changed to another character

		var last = {x: char.x, y: char.y, alpha: char.alpha, color: char.color, shader: char.shader, scaleX: char.scale.x, scaleY: char.scale.y,
			offsetX: char.offset.x, offsetY: char.offset.y, frame: char.frame};
		#if cpp
		var place = objects.ModelStage.map(char, x, y);
		char.setPosition(place.x, place.y);
		#else
		char.setPosition(x, y);
		#end
		char.color = color;
		char.alpha = alpha * last.alpha;
		char.scale.scale(size);
		if (copyShader != null) char.shader = copyShader;
		if (pose != null)
		{
			char.frame = pose;
			char.offset.set(poseX, poseY);
		}

		#if cpp
		Character3D.sameFrame = true;
		#end
		char.draw();
		#if cpp
		Character3D.sameFrame = false;
		#end

		char.setPosition(last.x, last.y);
		char.color = last.color;
		char.alpha = last.alpha;
		char.scale.set(last.scaleX, last.scaleY);
		char.shader = last.shader;
		if (pose != null)
		{
			char.frame = last.frame;
			char.offset.set(last.offsetX, last.offsetY);
		}
	}

	override public function destroy()
	{
		char = null;
		pose = null;
		sheet = null;
		copyShader = null;
		super.destroy();
	}
}
