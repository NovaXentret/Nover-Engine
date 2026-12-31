package backend.model3d;

/** "wind" on the JSON of a stage **/
typedef WindData =
{
	/** 1 is what the limo stage uses. Positive X blows to the right, and positive Y blows up. **/
	@:optional var x:Null<Float>;
	@:optional var y:Null<Float>;
	/** How much it ripples, 0 is a constant wind and 1 is normal **/
	@:optional var flutter:Null<Float>;
}

/** Wind of the current stage. It only moves the bones of 3D models that have physics (check `PhysBones`). **/
class Wind
{
	public static var x:Float = 0;
	public static var y:Float = 0;
	public static var flutter:Float = 1;

	static var listening:Bool = false;
	static var tween:FlxTween = null;

	/** `null` is no wind **/
	public static function load(data:WindData)
	{
		change(data != null && data.x != null ? data.x : 0, data != null && data.y != null ? data.y : 0, data != null && data.flutter != null ? data.flutter : 1);
	}

	/** `duration` is in seconds, for changing it slowly **/
	public static function change(newX:Float, newY:Float = 0, newFlutter:Float = 1, duration:Float = 0)
	{
		if (!listening) // The wind of a stage shouldn't reach the menus
		{
			listening = true;
			FlxG.signals.preStateSwitch.add(clear);
		}
		if (tween != null) tween.cancel();
		tween = null;

		var lastX:Float = x;
		var lastY:Float = y;
		var lastFlutter:Float = flutter;
		function update(amount:Float)
		{
			x = lastX + (newX - lastX) * amount;
			y = lastY + (newY - lastY) * amount;
			flutter = lastFlutter + (newFlutter - lastFlutter) * amount;
		}
		if (duration > 0) tween = FlxTween.num(0, 1, duration, {ease: FlxEase.sineInOut}, update);
		else update(1);
	}

	public static function clear()
	{
		if (tween != null) tween.cancel();
		tween = null;
		x = y = 0;
		flutter = 1;
	}
}
