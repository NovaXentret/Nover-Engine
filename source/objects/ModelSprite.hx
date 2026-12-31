package objects;

#if cpp
import backend.model3d.ModelActor;

/** A 3D model for stages, or anything else that isn't a character. It can be used like any other sprite. **/
class ModelSprite extends FlxSprite
{
	public var actor(default, null):ModelActor;

	/** Where the model is looking, in degrees. 0 is to the camera, and 90 to the right. **/
	public var yaw:Float = 0;
	/** Degrees that the camera is looking down **/
	public var pitch:Float = 4;
	/** How much it turns every second **/
	public var spin:Float = 0;

	var pendingTime:Float = 0;
	/** Doesn't change with tweens, the blocks would change their size **/
	var pixelScale:Float = 1;

	/** `file` is inside of the "models" folder, and `modelHeight` is in pixels **/
	public function new(x:Float = 0, y:Float = 0, ?file:String, modelHeight:Float = 500)
	{
		super(x, y);
		if (file != null) loadModel({file: file, height: modelHeight});
	}

	public function loadModel(data:ModelData):ModelSprite
	{
		if (actor != null) actor.dispose();
		actor = ModelActor.load(data, ClientPrefs.data.antialiasing);
		if (actor == null)
		{
			makeGraphic(1, 1, FlxColor.TRANSPARENT);
			return this;
		}

		pitch = actor.view.cameraPitch;
		antialiasing = ClientPrefs.data.antialiasing;
		frames = actor.graphic.imageFrame;
		updateHitbox();
		for (clip in actor.model.clips) addAnimation(clip.substr(clip.lastIndexOf('|') + 1), clip);
		return this;
	}

	public function addAnimation(name:String, source:String, fps:Float = 24, loop:Bool = true)
	{
		var length:Int = actor != null ? actor.addAnimation(name, source) : 0;
		if (length > 0) animation.add(name, [for (_ in 0...length) 0], fps, loop);
		else trace('Animation "$source" was not found!');
	}

	public function playAnim(name:String, forced:Bool = false, reversed:Bool = false, startFrame:Int = 0)
	{
		var starts:Bool = forced || animation.curAnim == null || animation.curAnim.name != name || animation.curAnim.finished;
		animation.play(name, forced, reversed, startFrame);
		if (actor != null && starts) actor.startAnimation(name);
	}

	override public function updateHitbox():Void
	{
		if (actor == null)
		{
			super.updateHitbox();
			return;
		}
		pixelScale = scale.x;
		width = Math.abs(scale.x) * actor.bodyWidth;
		height = Math.abs(scale.y) * actor.bodyHeight;
		offset.set(-0.5 * (width - actor.bodyWidth), -0.5 * (height - actor.bodyHeight));
		origin.set(actor.marginX + actor.bodyWidth / 2, actor.marginY + actor.bodyHeight / 2);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		yaw += spin * elapsed;
		pendingTime += elapsed;
	}

	override public function draw()
	{
		if (actor == null || alpha < 0.001 || !visible) return;

		actor.view.yaw = yaw + (actor.data.rotation != null ? actor.data.rotation : 0);
		actor.view.cameraPitch = pitch;
		actor.setPixelated(PlayState.isPixelStage, pixelScale);
		actor.update(this, pendingTime);
		pendingTime = 0;

		var lastAntialiasing:Bool = antialiasing;
		if (actor.view.pixelSize > 0) antialiasing = false;
		offset.add(actor.marginX, actor.marginY);
		super.draw();
		offset.subtract(actor.marginX, actor.marginY);
		antialiasing = lastAntialiasing;
	}

	override public function destroy()
	{
		if (actor != null) actor.dispose();
		actor = null;
		super.destroy();
	}
}
#end
