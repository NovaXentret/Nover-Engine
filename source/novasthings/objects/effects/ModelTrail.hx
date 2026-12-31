package novasthings.objects.effects;

#if cpp
import backend.model3d.ModelActor;
import flixel.FlxBasic;
import flixel.graphics.FlxGraphic;
import objects.Character3D;
import openfl.Lib;
import openfl.display.BitmapData;
import openfl.display3D.textures.RectangleTexture;

/**
 * Like `FlxTrail`, but for 3D characters. Those only have one image that changes all the time,
 * so each copy keeps its own image of how the character was before.
 */
class ModelTrail extends FlxBasic
{
	var char:Character3D;
	var actor:ModelActor = null;
	/** From the oldest to the newest **/
	var copies:Array<ModelTrailCopy> = [];
	var length:Int;
	/** Seconds between each copy **/
	var delay:Float;
	var alpha:Float;
	var fade:Float;
	var time:Float = 0;

	/** The defaults are the ones of Spirit **/
	public function new(char:Character3D, length:Int = 4, delay:Float = 0.4, alpha:Float = 0.3, fade:Float = 0.069)
	{
		super();
		this.char = char;
		this.length = length;
		this.delay = delay;
		this.alpha = alpha;
		this.fade = fade;
	}

	override public function update(elapsed:Float)
	{
		super.update(elapsed);
		time += elapsed;
	}

	override public function draw()
	{
		// It's almost invisible when the opponent changes to another character
		var current:ModelActor = char != null && char.exists && char.visible && char.alpha >= 0.001 ? char.actor : null;
		if (current != actor)
		{
			clear();
			actor = current;
		}
		if (actor == null) return;

		// This is behind the character, so the image is still the one of the last frame
		if (time >= delay)
		{
			time %= delay;
			var copy:ModelTrailCopy = copies.length < length ? new ModelTrailCopy(actor) : copies.shift();
			copy.take(char);
			copies.push(copy);
		}
		for (i => copy in copies)
		{
			copy.alpha = Math.max(0, alpha - fade * (copies.length - 1 - i)) * char.alpha;
			copy.cameras = cameras;
			copy.draw();
		}
	}

	function clear()
	{
		for (copy in copies) copy.destroy();
		copies = [];
		time = 0;
	}

	override public function destroy()
	{
		clear();
		char = null;
		actor = null;
		super.destroy();
	}
}

private class ModelTrailCopy extends FlxSprite
{
	var texture:RectangleTexture;

	public function new(actor:ModelActor)
	{
		super();
		texture = Lib.current.stage.context3D.createRectangleTexture(actor.view.width, actor.view.height, BGRA, true);
		loadGraphic(FlxGraphic.fromBitmapData(BitmapData.fromTexture(texture), false, null, false));
	}

	/** Keeps how the character looks right now **/
	public function take(char:Character3D)
	{
		var actor:ModelActor = char.actor;
		actor.view.copyTo(texture);
		setPosition(char.x, char.y);
		offset.set(char.offset.x + actor.marginX, char.offset.y + actor.marginY);
		origin.copyFrom(char.origin);
		scale.copyFrom(char.scale);
		scrollFactor.copyFrom(char.scrollFactor);
		angle = char.angle;
		color = char.color;
		antialiasing = char.antialiasing && actor.view.pixelSize <= 0;
	}

	override public function destroy()
	{
		super.destroy();
		if (texture != null) texture.dispose();
		texture = null;
	}
}
#end
