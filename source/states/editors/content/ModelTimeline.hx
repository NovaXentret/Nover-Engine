package states.editors.content;

#if cpp
import backend.model3d.ModelActor;
import openfl.display.BitmapData;
import openfl.display.Shape;

/** The time of an animation and its keys. Used by the 3D Character Editor. **/
class ModelTimeline extends FlxSpriteGroup
{
	static inline final BORDER:Int = 14;
	static inline final KEY_Y:Int = 26;

	/** Seconds **/
	public var duration:Float = 1;
	public var time:Float = 0;
	public var keys(default, set):Array<Float> = [];

	public var onScrub:Float->Void;
	/** Index and new time, while a key is being dragged **/
	public var onMoveKey:(Int, Float)->Void;
	public var onMoveEnd:Void->Void;

	public var isDragging(default, null):Bool = false;
	var draggedKey:Int = -1;
	var movedKey:Bool = false;

	var barWidth:Int;
	var barHeight:Int;
	var lastDuration:Float = -1;
	var marks:FlxSpriteGroup;
	var diamonds:FlxSpriteGroup;
	var cursor:FlxSprite;

	public function new(x:Float, y:Float, width:Int, height:Int)
	{
		super(x, y);
		barWidth = width;
		barHeight = height;
		add(box(0, 0, width, height, 0xFF15151C));
		add(box(0, KEY_Y - 9, width, 18, 0xFF262633));
		add(marks = new FlxSpriteGroup());
		add(cursor = box(0, 0, 2, height, 0xFFFF4060));
		add(diamonds = new FlxSpriteGroup());
	}

	static function box(x:Float, y:Float, width:Float, height:Float, color:FlxColor):FlxSprite
	{
		var sprite:FlxSprite = new FlxSprite(x, y).makeGraphic(1, 1, FlxColor.WHITE);
		sprite.scale.set(width, height);
		sprite.updateHitbox();
		sprite.color = color;
		return sprite;
	}

	static function diamond():FlxSprite
	{
		var shape:Shape = new Shape();
		shape.graphics.lineStyle(1.5, 0x000000);
		shape.graphics.beginFill(0xFFFFFF);
		shape.graphics.drawPath(openfl.Vector.ofArray([1, 2, 2, 2, 2]), openfl.Vector.ofArray([8.0, 1, 15, 8, 8, 15, 1, 8, 8, 1]));
		var bitmap:BitmapData = new BitmapData(16, 16, true, 0);
		bitmap.draw(shape);
		var sprite:FlxSprite = new FlxSprite().loadGraphic(bitmap, false, 0, 0, false, 'modelTimelineKey');
		sprite.antialiasing = true;
		return sprite;
	}

	function set_keys(value:Array<Float>):Array<Float>
	{
		while (diamonds.length < value.length) diamonds.add(diamond());
		return keys = value;
	}

	inline function toX(time:Float):Float
		return x + BORDER + time / Math.max(0.0001, duration) * (barWidth - BORDER * 2);

	/** Always on a frame **/
	function toTime(mouseX:Float):Float
	{
		var time:Float = (mouseX - x - BORDER) / (barWidth - BORDER * 2) * duration;
		return Math.max(0, Math.min(duration, Math.round(time * ModelActor.FPS) / ModelActor.FPS));
	}

	function drawMarks()
	{
		lastDuration = duration;
		for (mark in marks.members) mark.destroy();
		marks.clear();

		var frames:Int = Math.floor(duration * ModelActor.FPS + 0.01);
		var step:Int = 1;
		for (option in [1, 2, 4, 6, 12, 24, 48, 120, 240])
		{
			step = option;
			if (frames / option <= 40) break;
		}
		var frame:Int = 0;
		while (frame <= frames)
		{
			var markX:Float = toX(frame / ModelActor.FPS) - x;
			marks.add(box(markX, KEY_Y - 9, 1, 18, 0xFF50505E));
			var text:FlxText = new FlxText(markX - 20, 1, 40, Std.string(frame), 8);
			text.alignment = CENTER;
			text.color = 0xFF9090A0;
			marks.add(text);
			frame += step;
		}
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (duration != lastDuration) drawMarks();

		var mouse:FlxPoint = FlxG.mouse.getPositionInCameraView(camera);
		var isOver:Bool = mouse.x >= x && mouse.x <= x + barWidth && mouse.y >= y && mouse.y <= y + barHeight;
		if (FlxG.mouse.justPressed && isOver)
		{
			isDragging = true;
			movedKey = false;
			draggedKey = -1;
			var best:Float = 9;
			for (i => key in keys)
			{
				var distance:Float = Math.abs(toX(key) - mouse.x);
				if (distance >= best || Math.abs(mouse.y - y - KEY_Y) > 12) continue;
				best = distance;
				draggedKey = i;
			}
			onScrub(draggedKey >= 0 ? keys[draggedKey] : toTime(mouse.x));
		}
		else if (isDragging && FlxG.mouse.pressed && FlxG.mouse.justMoved)
		{
			var wanted:Float = toTime(mouse.x);
			if (draggedKey < 0) onScrub(wanted);
			else if (Math.abs(keys[draggedKey] - wanted) > 0.001 && !Lambda.exists(keys, key -> Math.abs(key - wanted) < 0.02))
			{
				movedKey = true;
				onMoveKey(draggedKey, wanted);
				onScrub(wanted);
			}
		}
		if (isDragging && !FlxG.mouse.pressed)
		{
			isDragging = false;
			if (movedKey) onMoveEnd();
		}

		cursor.x = toX(Math.min(time, duration)) - 1;
		for (i => sprite in diamonds.members)
		{
			sprite.visible = i < keys.length && keys[i] <= duration + 0.001;
			if (!sprite.visible) continue;
			sprite.setPosition(toX(keys[i]) - 8, y + KEY_Y - 8);
			sprite.color = Math.abs(keys[i] - time) < 0.5 / ModelActor.FPS ? 0xFFFFE060 : 0xFFE08020;
		}
	}
}
#end
