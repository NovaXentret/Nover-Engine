package states.editors.content;

#if cpp
import backend.model3d.Animator3D;
import openfl.display.BitmapData;
import openfl.geom.Rectangle;

private typedef FaceRow =
{
	var back:FlxSprite;
	var name:FlxText;
	var curve:FlxSprite;
	var cursor:FlxSprite;
	var bar:FlxSprite;
	var fill:FlxSprite;
	var value:FlxText;
	/** The blendshape that's on the graph **/
	var drawn:Int;
}

/**
 * Every blendshape of a model: its weight right now, and how it changes during the animation.
 * Used by the 3D Character Editor.
 */
class ModelFaceList extends FlxSpriteGroup
{
	public static inline final MOMENTS:Int = 80;
	static inline final ROW:Int = 22;
	static inline final CURVE_X:Int = 122;
	static inline final BAR_X:Int = 212;
	static inline final BAR_WIDTH:Int = 86;

	static inline final FROM_ANIMATION:Int = 0xFF50B0FF;
	static inline final FROM_EDIT:Int = 0xFFFFA030;

	public var animator:Animator3D;
	/** From `Animator3D.faceCurves` **/
	public var curves(default, set):Array<Array<Float>> = [];
	/** From 0 to 1 **/
	public var progress:Float = 0;
	public var search(default, set):String = '';
	public var onlyUsed(default, set):Bool = false;
	/** Blendshape that was clicked, or -1 **/
	public var selected:Int = -1;

	/** `finished` is true when the mouse is released **/
	public var onChange:(shape:Int, weight:Float, finished:Bool)->Void;
	public var onReset:Int->Void;
	public var onSelect:Int->Void;
	public var isEdited:Int->Bool;

	public var isDragging(default, null):Bool = false;
	var dragged:Int = -1;
	var draggedWeight:Float = 0;

	var rows:Array<FaceRow> = [];
	var shown:Array<Int> = [];
	var scroll:Int = 0;
	var scrollBar:FlxSprite;
	var emptyText:FlxText;

	public function new(x:Float, y:Float, count:Int)
	{
		super(x, y);
		for (i in 0...count)
		{
			var rowY:Float = i * ROW;
			var row:FaceRow = {
				back: box(0, rowY, 328, ROW - 1, 0xFF22222C),
				name: new FlxText(2, rowY + 4, CURVE_X - 4, '', 8),
				curve: new FlxSprite(CURVE_X, rowY + 2).loadGraphic(new BitmapData(MOMENTS, ROW - 5, true, 0), false, 0, 0, true),
				cursor: box(CURVE_X, rowY + 1, 1, ROW - 3, FlxColor.WHITE),
				bar: box(BAR_X, rowY + 4, BAR_WIDTH, ROW - 9, 0xFF101016),
				fill: box(BAR_X, rowY + 4, BAR_WIDTH, ROW - 9, FlxColor.WHITE),
				value: new FlxText(BAR_X + BAR_WIDTH + 1, rowY + 4, 30, '', 8),
				drawn: -1
			};
			row.name.wordWrap = false;
			row.curve.graphic.persist = false;
			row.fill.origin.set();
			row.fill.offset.set();
			for (sprite in [row.back, row.name, row.curve, row.cursor, row.bar, row.fill, row.value]) add(sprite);
			rows.push(row);
		}
		add(scrollBar = box(325, 0, 3, 10, 0xFF8080A0));
		add(emptyText = new FlxText(0, 30, 328, '', 8));
		emptyText.alignment = CENTER;
	}

	static function box(x:Float, y:Float, width:Float, height:Float, color:FlxColor):FlxSprite
	{
		var sprite:FlxSprite = new FlxSprite(x, y).makeGraphic(1, 1, FlxColor.WHITE);
		sprite.scale.set(width, height);
		sprite.updateHitbox();
		sprite.color = color;
		return sprite;
	}

	function set_curves(value:Array<Array<Float>>)
	{
		curves = value;
		for (row in rows) row.drawn = -1;
		if (onlyUsed && !isDragging) filter();
		return value;
	}

	function set_search(value:String):String
	{
		search = value;
		filter(true);
		return value;
	}

	function set_onlyUsed(value:Bool):Bool
	{
		onlyUsed = value;
		filter(true);
		return value;
	}

	static inline function isTitle(name:String):Bool
		return ~/^[-=_*#~ ]{3}/.match(name);

	/** If it does something during this animation **/
	function isUsed(shape:Int):Bool
	{
		if (isEdited(shape)) return true;
		if (shape < curves.length)
			for (weight in curves[shape]) if (Math.abs(weight) > 0.005) return true;
		return false;
	}

	public function filter(goUp:Bool = false)
	{
		if (animator == null) return;
		var wanted:String = search.trim().toLowerCase();
		shown = [
			for (i => name in animator.model.morphs)
				if (name.length > 0 && (wanted.length < 1 || (name.toLowerCase().contains(wanted) && !isTitle(name))) && (!onlyUsed || (!isTitle(name) && isUsed(i)))) i
		];
		if (goUp) scroll = 0;
		emptyText.text = animator.model.morphs.length < 1 ? 'This model has no blendshapes.'
			: (onlyUsed && wanted.length < 1 ? 'This animation doesn\'t use any blendshape yet.' : 'Nothing was found.');
	}

	function drawCurve(row:FaceRow, shape:Int)
	{
		row.drawn = shape;
		var pixels:BitmapData = row.curve.pixels;
		var height:Int = pixels.height;
		pixels.lock();
		pixels.fillRect(pixels.rect, 0xFF101016);
		var curve:Array<Float> = shape < curves.length ? curves[shape] : [];
		var color:FlxColor = isEdited(shape) ? FROM_EDIT : FROM_ANIMATION;
		var shade:FlxColor = color;
		shade.alphaFloat = 0.35;
		for (i => weight in curve)
		{
			var size:Int = Math.round(Math.max(0, Math.min(1, weight)) * (height - 2));
			if (size < 1) continue;
			pixels.fillRect(new Rectangle(i, height - size, 1, size), shade);
			pixels.fillRect(new Rectangle(i, height - size - 1, 1, 2), color);
		}
		pixels.unlock();
		row.curve.dirty = true;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (animator == null) return;

		var mouse:FlxPoint = FlxG.mouse.getPositionInCameraView(camera);
		var isOver:Bool = PsychUIInputText.focusOn == null && mouse.x >= x && mouse.x < x + 328 && mouse.y >= y && mouse.y < y + rows.length * ROW;
		if (isOver && FlxG.mouse.wheel != 0) scroll -= FlxG.mouse.wheel * 3;
		scroll = Std.int(Math.max(0, Math.min(shown.length - rows.length, scroll)));

		var over:Int = isOver && !isDragging ? shown[scroll + Std.int((mouse.y - y) / ROW)] ?? -1 : -1;
		if (over >= 0 && isTitle(animator.model.morphs[over])) over = -1;
		if (over >= 0)
		{
			if (FlxG.mouse.justPressedRight) onReset(over);
			else if (FlxG.mouse.justPressed)
			{
				if (mouse.x >= x + BAR_X - 4)
				{
					isDragging = true;
					dragged = over;
					draggedWeight = -1;
				}
				else selected = selected == over ? -1 : over;
				if (isDragging) selected = over;
				onSelect(selected);
			}
		}
		if (isDragging)
		{
			var weight:Float = Math.round(Math.max(0, Math.min(1, (mouse.x - x - BAR_X) / BAR_WIDTH)) * 100) / 100;
			var finished:Bool = !FlxG.mouse.pressed;
			if (weight != draggedWeight && !finished) onChange(dragged, draggedWeight = weight, false);
			if (finished)
			{
				isDragging = false;
				onChange(dragged, draggedWeight, true);
			}
		}

		for (i => row in rows)
		{
			var shape:Null<Int> = shown[scroll + i];
			var exists:Bool = shape != null && scroll + i < shown.length;
			var title:Bool = exists && isTitle(animator.model.morphs[shape]);
			row.back.visible = row.name.visible = exists;
			row.curve.visible = row.cursor.visible = row.bar.visible = row.fill.visible = row.value.visible = exists && !title;
			if (!exists) continue;

			var name:String = animator.model.morphs[shape];
			if (row.name.text != name) row.name.text = name;
			if (title)
			{
				row.back.color = 0xFF3A3A4C;
				row.name.color = 0xFFC0C0D8;
				continue;
			}

			if (row.drawn != shape) drawCurve(row, shape);
			var weight:Float = isDragging && shape == dragged ? draggedWeight : animator.morphs[shape];
			var edited:Bool = isEdited(shape);
			row.back.color = shape == selected ? 0xFF46466A : (shape == over ? 0xFF30303E : 0xFF22222C);
			row.name.color = edited ? FROM_EDIT : (weight > 0.01 ? FlxColor.WHITE : 0xFF9090A0);
			row.cursor.x = row.curve.x + progress * (MOMENTS - 1);
			row.fill.visible = weight > 0.005;
			row.fill.scale.x = Math.max(0, Math.min(1, weight)) * BAR_WIDTH;
			row.fill.color = edited ? FROM_EDIT : FROM_ANIMATION;
			var percent:String = Math.round(weight * 100) + '%';
			if (row.value.text != percent) row.value.text = percent;
			row.value.color = row.name.color;
		}
		emptyText.visible = shown.length < 1;
		scrollBar.visible = shown.length > rows.length;
		if (scrollBar.visible)
		{
			var total:Float = rows.length * ROW;
			scrollBar.scale.y = Math.max(12, total * rows.length / shown.length);
			scrollBar.updateHitbox();
			scrollBar.y = y + (total - scrollBar.height) * scroll / (shown.length - rows.length);
		}
	}
}
#end
