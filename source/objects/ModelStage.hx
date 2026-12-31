package objects;

#if cpp
import backend.model3d.Model3D;
import backend.model3d.ModelActor;
import backend.model3d.NativeModel;
import backend.model3d.Quat;
import backend.model3d.Stage3DData;
import backend.model3d.StageView;
import backend.model3d.Vec;
import flixel.graphics.FlxGraphic;
import flixel.graphics.tile.FlxDrawBaseItem;
import flixel.graphics.tile.FlxDrawQuadsItem;
import openfl.Lib;
import openfl.display.BitmapData;
import openfl.display.GradientType;
import openfl.display.Shape;
import openfl.geom.Matrix;

/** How a character was before getting moved to its place on the 3D stage **/
private typedef Placement =
{
	var char:Character;
	var x:Float;
	var y:Float;
	var scaleX:Float;
	var scaleY:Float;
	/** Its feet, before and after **/
	var fromX:Float;
	var fromY:Float;
	var toX:Float;
	var toY:Float;
	var sizeX:Float;
	var size:Float;
	/** Pixels that it goes down for each pixel to the right, when it's a flat character that turned **/
	var slant:Float;
}

/**
 * The background of a 3D stage. It follows the camera of the game, and can turn around the characters.
 * It has to be behind them: when it gets drawn, it moves them to where they are on the stage (only until the frame ends).
 */
class ModelStage extends FlxSprite
{
	public static var current(default, null):ModelStage = null;

	public var data(default, null):Stage3DData;
	public var view(default, null):StageView;

	/** Degrees that the camera moved around the characters. Positive goes to the right, and up. **/
	public var turnX:Float = 0;
	public var turnY:Float = 0;
	/** Added to the others, for movement that goes with the music **/
	public var swingX:Float = 0;
	public var swingY:Float = 0;

	public var gf:Character;
	public var dad:Character;
	public var boyfriend:Character;

	var placed:Array<Placement> = [];
	var rotation:Quat = new Quat();
	var target:Vec = new Vec();
	var shadow:FlxSprite;
	var lastView:String = '';

	public function new(data:Stage3DData)
	{
		super();
		scrollFactor.set();
		moves = false;
		shadow = makeShadow();
		load(data);
		current = this;
		FlxG.signals.postDraw.add(restore);
	}

	static inline function either(value:Null<Float>, other:Float):Float
		return value != null ? value : other;

	/** It can be called again after changing the data **/
	public function load(data:Stage3DData)
	{
		var sameFile:Bool = this.data != null && view != null && view.path == data.file;
		this.data = data;
		lastView = '';
		if (!sameFile)
		{
			disposeView();
			var hasFile:Bool = data.file != null && data.file.trim().length > 0;
			var model:Model3D = hasFile ? ModelActor.openModel(data.file) : null;
			if (model != null)
			{
				// Sharp on big windows, but without wasting time on small ones
				var size:Float = FlxMath.bound(Lib.current.stage.stageHeight / FlxG.height, 1, 1.5);
				var smooth:Bool = ClientPrefs.data.antialiasing && !ClientPrefs.data.lowQuality;
				view = new StageView(model, Math.ceil(FlxG.width * size), Math.ceil(FlxG.height * size), smooth ? 2 / Math.sqrt(size) : 0);
				view.path = data.file;
				var graphic:FlxGraphic = FlxGraphic.fromBitmapData(view.bitmap, false, null, false);
				graphic.persist = true;
				frames = graphic.imageFrame;
				antialiasing = ClientPrefs.data.antialiasing;
				bottom = Math.POSITIVE_INFINITY;
				for (chunk in model.chunks) bottom = Math.min(bottom, NativeModel.chunkBounds(model.id, chunk.id, 1, 0));
			}
			else makeGraphic(1, 1, FlxColor.TRANSPARENT);
		}
		if (view != null)
		{
			view.brightness = either(data.brightness, 1);
			view.ambient = either(data.ambient, 0.62);
			view.light = either(data.light, 0.55);
			view.hidden = data.hide != null ? data.hide : [];
			view.pixelsPerMeter = pixelsPerMeter();
			view.cameraDistance = distance();
			view.raise = either(data.camera_height, 3);
		}
	}

	/** The lowest point of the model **/
	var bottom:Float = 0;

	inline function pixelsPerMeter():Float
		return Math.max(1, either(data.scale, 75));

	inline function distance():Float
		return Math.max(2, either(data.distance, 20));

	inline function centerX():Float
		return data.position != null ? data.position[0] : 680;

	inline function floorY():Float
		return data.position != null ? data.position[1] : 850;

	inline function floorHeight():Float
		return bottom + either(data.floor, 0);

	/** Where a point of the stage is seen, on the positions of the game. `size` is 1 at the depth of the characters. **/
	function project(point:Vec, camera:FlxCamera):{x:Float, y:Float, size:Float}
	{
		var raise:Float = either(data.camera_height, 3);
		var p:Vec = rotation.rotate(point.sub(target));
		var size:Float = distance() / Math.max(0.5, distance() - p.z);
		return {
			x: camera.scroll.x + camera.width / 2 + p.x * size * pixelsPerMeter(),
			y: camera.scroll.y + camera.height / 2 - ((p.y - raise) * size + raise) * pixelsPerMeter(),
			size: size
		};
	}

	function place(char:Character, depth:Float, camera:FlxCamera)
	{
		if (char == null || !char.exists || !char.visible || char.alpha < 0.001) return;

		var x:Float = char.x + char.width / 2;
		var y:Float = char.y + char.height;
		var z:Float = either(data.depth, 0) + depth;
		var to = project(new Vec((x - centerX()) / pixelsPerMeter(), floorHeight() - (y - floorY()) / pixelsPerMeter(), z), camera);
		var placement:Placement = {
			char: char, x: char.x, y: char.y, scaleX: char.scale.x, scaleY: char.scale.y,
			fromX: x, fromY: y, toX: to.x, toY: to.y, sizeX: to.size, size: to.size, slant: 0
		};

		var strength:Float = either(data.shadows, 0.45) * char.alpha;
		if (strength > 0)
		{
			var ground = project(new Vec((x - centerX()) / pixelsPerMeter(), floorHeight(), z), camera);
			// The floor looks flatter with the camera closer to it
			var up:Float = (target.y - floorHeight() + either(data.camera_height, 3)) / distance() + Math.sin((turnY + swingY) * Math.PI / 180);
			var width:Float = Math.min(char.width, char.height) * 1.15 * ground.size;
			shadow.alpha = strength;
			shadow.cameras = cameras;
			shadow.setGraphicSize(Math.max(1, width), Math.max(1, width * FlxMath.bound(up, 0.05, 1)));
			shadow.updateHitbox();
			shadow.setPosition(ground.x - shadow.width / 2, ground.y - shadow.height / 2);
			shadow.draw();
		}

		if (data.turn_2d != false && !Character3D.is3D(char)) flatten(placement, z, camera);
		placed.push(placement);
		var pos = mapPosition(placement, char.x, char.y);
		char.scale.set(placement.scaleX * placement.sizeX, placement.scaleY * placement.size);
		char.setPosition(pos.x, pos.y);
		if (Character3D.is3D(char))
		{
			var model:Character3D = cast char;
			model.stageYaw = -(turnX + swingX);
			model.stagePitch = turnY + swingY;
		}
	}

	/** Makes a 2D character look like a flat model that stands on the stage **/
	function flatten(placement:Placement, z:Float, camera:FlxCamera)
	{
		var width:Float = placement.char.width;
		var height:Float = placement.char.height;
		if (width < 1 || height < 1) return;

		inline function at(x:Float, y:Float)
			return project(new Vec((x - centerX()) / pixelsPerMeter(), floorHeight() - (y - floorY()) / pixelsPerMeter(), z), camera);

		var left = at(placement.fromX - width / 2, placement.fromY - height / 2);
		var right = at(placement.fromX + width / 2, placement.fromY - height / 2);
		var top = at(placement.fromX, placement.fromY - height);
		var sizeX:Float = (right.x - left.x) / width;
		if (Math.abs(sizeX) < 0.02) sizeX = sizeX < 0 ? -0.02 : 0.02; // Seen from the side
		placement.sizeX = sizeX;
		placement.size = Math.max(0.02, (placement.toY - top.y) / height);
		placement.slant = (right.y - left.y) / width / sizeX;
	}

	/** Draws a character with the slant that it has on the 3D stage. Sprites can't do it, so it changes what was sent to the cameras. **/
	public static function drawSlanted(char:Character, draw:Void->Void)
	{
		var placement:Placement = null;
		if (current != null)
			for (other in current.placed)
				if (other.char == char) placement = other;
		if (placement == null || placement.slant == 0)
		{
			draw();
			return;
		}

		@:privateAccess
		{
			var cameras:Array<FlxCamera> = char.cameras;
			var before = [for (camera in cameras) {item: camera._currentDrawItem, quads: transformsOf(camera._currentDrawItem)}];
			draw();
			for (i => camera in cameras)
			{
				var item = before[i].item;
				var start:Int = before[i].quads;
				if (item == null)
				{
					item = camera._headOfDrawStack;
					start = 0;
				}
				var anchor:Float = placement.toX - camera.scroll.x * char.scrollFactor.x;
				while (item != null)
				{
					if (Std.isOfType(item, FlxDrawQuadsItem))
					{
						var t = cast(item, FlxDrawQuadsItem).transforms;
						while (start < t.length)
						{
							t[start + 1] += t[start] * placement.slant;
							t[start + 3] += t[start + 2] * placement.slant;
							t[start + 5] += (t[start + 4] - anchor) * placement.slant;
							start += 6;
						}
					}
					start = 0;
					item = item.next;
				}
			}
		}
	}

	static function transformsOf(item:FlxDrawBaseItem<Dynamic>):Int
	{
		@:privateAccess
		return Std.isOfType(item, FlxDrawQuadsItem) ? cast(item, FlxDrawQuadsItem).transforms.length : 0;
	}

	/** Where something that uses the image of a character should be, if it was on this position **/
	function mapPosition(placement:Placement, x:Float, y:Float):{x:Float, y:Float}
	{
		var char:Character = placement.char;
		var left:Float = char.offset.x - char.origin.x;
		var top:Float = char.offset.y - char.origin.y;
		if (Character3D.is3D(char))
		{
			left += cast(char, Character3D).actor.marginX;
			top += cast(char, Character3D).actor.marginY;
		}
		return {
			x: placement.toX + (x - left - placement.fromX) * placement.sizeX + left,
			y: placement.toY + (y - top - placement.fromY) * placement.size + top
		};
	}

	/** The same position if there's no 3D stage. Used by effects that draw characters again. **/
	public static function map(char:Character, x:Float, y:Float):{x:Float, y:Float}
	{
		if (current != null)
			for (placement in current.placed)
				if (placement.char == char) return current.mapPosition(placement, x, y);
		return {x: x, y: y};
	}

	function restore()
	{
		for (placement in placed)
		{
			if (placement.char.scale == null) continue; // It was destroyed
			placement.char.setPosition(placement.x, placement.y);
			placement.char.scale.set(placement.scaleX, placement.scaleY);
		}
		if (placed.length > 0) placed = [];
	}

	override public function draw()
	{
		restore();
		var camera:FlxCamera = cameras[0];
		var yaw:Float = -(turnX + swingX);
		var pitch:Float = turnY + swingY;
		rotation = Quat.euler(pitch, 0, 0) * Quat.euler(0, yaw, 0);
		target = new Vec(
			(camera.scroll.x + camera.width / 2 - centerX()) / pixelsPerMeter(),
			floorHeight() - (camera.scroll.y + camera.height / 2 - floorY()) / pixelsPerMeter(),
			either(data.depth, 0));

		if (view != null && visible && alpha > 0)
		{
			// A bit bigger than the screen, so shaking or rotating it doesn't show the borders
			var angle:Float = Math.abs(camera.angle % 180) * Math.PI / 180;
			var cover:Float = (Math.abs(Math.cos(angle)) + Math.sin(angle) * camera.width / camera.height) * 1.03 / camera.zoom;
			view.viewWidth = camera.width * cover;
			view.viewHeight = camera.height * cover;
			view.targetX = target.x;
			view.targetY = target.y;
			view.targetZ = target.z;
			view.yaw = yaw;
			view.cameraPitch = pitch;
			var now:String = '${target.x} ${target.y} $yaw $pitch $cover';
			if (now != lastView) view.render();
			lastView = now;

			scale.set(view.viewWidth / view.width, view.viewHeight / view.height);
			updateHitbox();
			setPosition((camera.width - width) / 2, (camera.height - height) / 2);
			super.draw();
		}

		place(gf, either(data.gf_depth, 0), camera);
		place(dad, 0, camera);
		place(boyfriend, 0, camera);
	}

	static function makeShadow():FlxSprite
	{
		var shape:Shape = new Shape();
		var matrix:Matrix = new Matrix();
		matrix.createGradientBox(128, 128);
		shape.graphics.beginGradientFill(GradientType.RADIAL, [0x0A0010, 0x0A0010, 0x0A0010], [1, 0.75, 0], [0, 90, 255], matrix);
		shape.graphics.drawRect(0, 0, 128, 128);
		var bitmap:BitmapData = new BitmapData(128, 128, true, 0);
		bitmap.draw(shape);
		var sprite:FlxSprite = new FlxSprite().loadGraphic(FlxGraphic.fromBitmapData(bitmap, false, null, false));
		sprite.antialiasing = true;
		sprite.moves = false;
		return sprite;
	}

	function disposeView()
	{
		if (view != null) view.dispose();
		view = null;
	}

	override public function destroy()
	{
		FlxG.signals.postDraw.remove(restore);
		restore();
		if (current == this) current = null;
		gf = dad = boyfriend = null;
		disposeView();
		shadow = FlxDestroyUtil.destroy(shadow);
		super.destroy();
	}
}
#end
