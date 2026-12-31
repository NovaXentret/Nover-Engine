package novasthings.objects;

#if cpp
import objects.ModelStage;

/** Moves the camera of 3D stages. The Chart Editor only shows these events if the stage of the song is one. **/
class Stage3DEvents extends BaseStage
{
	/** Name and description of each event **/
	public static final list:Array<Array<String>> = [
		['Turn 3D Camera', "Moves the camera around the characters.\nOnly works on 3D stages.\n\nValue 1: Degrees to the right, and up (ex. \"25, 5\")\nLeave it empty to go back to the front.\n\nValue 2: How many beats it takes, and the ease\n(ex. \"4, quadInOut\"). 0 is instant."],
		['Swing 3D Camera', "Moves the camera from side to side with the music.\nOnly works on 3D stages. It can be used along with\n\"Turn 3D Camera\".\n\nValue 1: Degrees to the sides, and up (ex. \"8, 2\")\nLeave it empty to stop.\n\nValue 2: Beats between each swing, and the ease.\nDefault: \"1, quadOut\""]
	];

	var stage:ModelStage;

	var swingX:Float = 0;
	var swingY:Float = 0;
	var swingBeats:Int = 1;
	var swingEase:Float->Float = FlxEase.quadOut;
	var side:Int = 1;
	var turnTween:FlxTween;
	var swingTween:FlxTween;

	public function new(stage:ModelStage)
	{
		this.stage = stage;
		super();
	}

	override function createPost()
		updateCharacters();

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		updateCharacters();
	}

	/** They could change in the middle of the song **/
	function updateCharacters()
	{
		stage.gf = gf;
		stage.dad = dad;
		stage.boyfriend = boyfriend;
	}

	inline function beats(amount:Float):Float
		return amount * Conductor.crochet / 1000 / game.playbackRate;

	override function eventCalled(eventName:String, value1:String, value2:String, flValue1:Null<Float>, flValue2:Null<Float>, strumTime:Float)
	{
		if (eventName != 'Turn 3D Camera' && eventName != 'Swing 3D Camera') return;

		var degrees:Array<String> = CustomEvents.split(value1);
		var timing:Array<String> = CustomEvents.split(value2);
		var x:Float = CustomEvents.number(degrees[0], 0);
		var y:Float = CustomEvents.number(degrees[1], 0);
		if (eventName == 'Turn 3D Camera')
		{
			// Further than this only shows the back of the stage
			turn(FlxMath.bound(x, -80, 80), FlxMath.bound(y, -20, 80), CustomEvents.number(timing[0], 4), getEase(timing[1], FlxEase.quadInOut));
			return;
		}

		swingX = FlxMath.bound(x, -45, 45);
		swingY = FlxMath.bound(y, -20, 45);
		swingBeats = Std.int(Math.max(1, CustomEvents.number(timing[0], 1)));
		swingEase = getEase(timing[1], FlxEase.quadOut);
		if (swingX == 0 && swingY == 0) swing(0, 0, 2, FlxEase.quadInOut);
	}

	static function getEase(name:String, other:Float->Float):Float->Float
		return name != null && name.length > 0 ? psychlua.LuaUtils.getTweenEaseByString(name) : other;

	function turn(x:Float, y:Float, time:Float, ease:Float->Float)
	{
		turnTween?.cancel();
		turnTween = null;
		if (time <= 0)
		{
			stage.turnX = x;
			stage.turnY = y;
		}
		else turnTween = FlxTween.tween(stage, {turnX: x, turnY: y}, beats(time), {ease: ease});
	}

	function swing(x:Float, y:Float, time:Float, ease:Float->Float)
	{
		swingTween?.cancel();
		swingTween = FlxTween.tween(stage, {swingX: x, swingY: y}, beats(time), {ease: ease});
	}

	override function beatHit()
	{
		if ((swingX == 0 && swingY == 0) || !ClientPrefs.data.camZooms || curBeat % swingBeats != 0) return;
		side = -side;
		swing(swingX * side, swingY, swingBeats, swingEase);
	}
}
#end
