package backend.model3d;

#if cpp
import backend.model3d.ModelActor.ModelData;
import haxe.io.Bytes;
import openfl.display.BitmapData;
import openfl.display3D.IndexBuffer3D;

/**
 * Makes a health icon from the head of any model: it's drawn without the body, and with an outline like the other icons.
 * It's centered on the face, and what's below or too far from it fades out.
 */
class ModelIcon
{
	/** Size of each icon, and how many times bigger it's drawn before shrinking it to make the borders smooth **/
	static inline final SIZE:Int = 150;
	static inline final SCALE:Int = 5;
	static inline final OUTLINE:Int = 3;

	/** Three icons side by side: normal, losing and winning. `null` if the model couldn't be loaded. **/
	public static function make(data:ModelData):BitmapData
	{
		var model:Model3D = Model3D.get(ModelActor.findFile(data.file));
		if (model == null) return null;

		var size:Int = SIZE * SCALE;
		var view:ModelView = new ModelView(model, size, size, false);
		var animator:Animator3D = @:privateAccess new Animator3D(model, view, ModelActor.toMap(data.bones), ModelActor.toMap(data.face));
		animator.autoBlink = false;
		if (data.hide != null) view.hidden = data.hide;
		if (data.shapes != null)
			for (name in Reflect.fields(data.shapes))
				for (id in animator.face.get(name)) animator.fixedMorphs.set(id, Reflect.field(data.shapes, name));

		animator.set = AnimationSet3D.open('default');
		var idle = animator.find('idle');
		if (idle != null) animator.start(idle);

		var head:Int = animator.rig.parts.exists('head') ? animator.rig.parts.get('head') : -1;
		if (head >= 0) view.onlyIndices = headIndices(model, animator.rig, head);

		// The angle is a bit less than on the stage, so both eyes can be seen
		view.yaw = (data.rotation != null ? data.rotation : 0) + 24;
		view.brightness = data.brightness != null ? data.brightness * 1.05 : 1.3; // Icons are tiny, so they're brighter
		animator.rig.cameraYaw = view.yaw;
		if (data.look_at_camera != null) animator.rig.lookAmount = data.look_at_camera;
		view.ambient = 0.75;

		var sheet:BitmapData = new BitmapData(SIZE * 3, SIZE, true, 0);
		var pixels:Bytes = Bytes.alloc(size * size * 4);
		var faceSize:Float = 0; // Meters between the eyes and the mouth
		for (icon in 0...3)
		{
			var losing:Bool = icon == 1;
			var winning:Bool = icon == 2;
			// Looks down and gets a bit blue when losing, a face alone is hard to see on something this small
			// When winning it looks up with a big open smile, and it's a bit golden
			animator.previewShapes = animator.face.get(losing ? 'sad' : 'smile');
			if (losing || winning) animator.previewShapes = animator.previewShapes.concat(animator.face.get('aa'));
			if (winning) animator.previewShapes = animator.previewShapes.concat(animator.face.get('happy'));
			view.cameraPitch = losing ? 24 : (winning ? -10 : 2);
			view.tint = losing ? [0.6, 0.55, 0.95, 0.6] : [1.25, 1.15, 0.85, winning ? 0.5 : 0];
			for (_ in 0...2) animator.update(0, 0.9, 1);

			// Draws everything first to find out where the head is, and then again but closer
			var height:Float = 0.1;
			for (chunk in model.chunks) height = Math.max(height, NativeModel.chunkBounds(model.id, chunk.id, 1, 1));
			view.cameraDistance = height * 4.5;
			view.centerX = 0;
			view.pixelsPerMeter = size / (height * 1.6);
			view.groundY = size * 0.9;
			var hasFace:Bool = false;
			for (_ in 0...2)
			{
				view.render(pixels);
				removeLoose(pixels, size);
				var box = bounds(pixels, size);
				if (box == null) break;

				var eyes = shapeCenter(view, animator, 'blink');
				var mouth = shapeCenter(view, animator, 'aa');
				if (eyes != null && mouth != null && (faceSize > 0 || mouth.y - eyes.y > 2))
				{
					// From the top of the head (or its ears) to a bit below the mouth
					// Both icons use the size of the first one, since looking down makes the face look shorter
					if (faceSize <= 0) faceSize = (mouth.y - eyes.y) / view.pixelsPerMeter;
					var face:Float = faceSize * view.pixelsPerMeter;
					box.top = Std.int(Math.max(box.top, eyes.y - face * 7));
					box.bottom = Std.int(Math.min(box.bottom, mouth.y + face * 2.6));
					var half:Float = (box.bottom - box.top) / 2;
					var middle:Float = (eyes.x + mouth.x) / 2 - half * 0.12; // There's more head behind the face than in front of it
					box.left = Std.int(Math.max(box.left, middle - half));
					box.right = Std.int(Math.min(box.right, middle + half));
					hasFace = true;
				}

				var middleX:Float = (box.left + box.right) / 2;
				var middleY:Float = (box.top + box.bottom) / 2;
				var centerY:Float = (view.groundY - middleY) / view.pixelsPerMeter;
				view.centerX += (middleX - size / 2) / view.pixelsPerMeter;
				view.pixelsPerMeter *= (size - (OUTLINE + 2) * SCALE * 2) / Math.max(box.right - box.left, box.bottom - box.top);
				view.groundY = size / 2 + centerY * view.pixelsPerMeter;
			}
			view.render(pixels);
			removeLoose(pixels, size);
			finish(pixels, size, sheet, icon * SIZE, hasFace);
		}
		animator.dispose();
		return sheet;
	}

	/** Where a blendshape is on the image, `null` if the model doesn't have it **/
	static function shapeCenter(view:ModelView, animator:Animator3D, name:String):{x:Float, y:Float}
	{
		var sum:Bytes = Bytes.alloc(16);
		for (chunk in view.model.chunks)
			for (id in animator.face.get(name)) NativeModel.morphCenter(view.model.id, chunk.id, id, chunk.data, sum);
		var weight:Float = sum.getFloat(12);
		return weight > 0 ? view.project(new Vec(sum.getFloat(0) / weight, sum.getFloat(4) / weight, sum.getFloat(8) / weight)) : null;
	}

	/** Goes from 0 to 1 between two values **/
	static inline function fade(value:Float, from:Float, to:Float):Float
	{
		var t:Float = Math.max(0, Math.min(1, (value - from) / (to - from)));
		return t * t * (3 - 2 * t);
	}

	/** Fades the back of the head and what's below the face, but not much of the top and front **/
	static function roundFade(x:Float, y:Float):Float
	{
		x = x < 0.56 ? (0.56 - x) / 0.55 : (x - 0.56) / 0.6;
		y = y < 0.55 ? (0.55 - y) / 0.95 : (y - 0.55) / 0.43;
		return 1 - fade(Math.sqrt(x * x + y * y), 0.72, 1);
	}

	/** Triangles that follow the head, or something attached to it like ears and hair **/
	static function headIndices(model:Model3D, rig:Rig3D, head:Int):Array<IndexBuffer3D>
	{
		var mask:Bytes = Bytes.alloc(model.nodes.length + 1);
		for (i in 0...model.nodes.length) mask.set(i, @:privateAccess rig.isInside(i, head) ? 1 : 0);

		var context = openfl.Lib.current.stage.context3D;
		return [
			for (chunk in model.chunks)
			{
				var out:Bytes = Bytes.alloc(NativeModel.chunkIndices(model.id, chunk.id) * 2);
				var count:Int = NativeModel.filterIndices(model.id, chunk.id, mask, out);
				if (count < 3) null;
				else
				{
					var buffer:IndexBuffer3D = context.createIndexBuffer(count);
					buffer.uploadFromTypedArray(new lime.utils.UInt16Array(out.sub(0, count * 2)));
					buffer;
				}
			}
		];
	}

	/** Small things that aren't touching the head, like pieces of the neck **/
	static function removeLoose(pixels:Bytes, size:Int)
	{
		var group:Array<Int> = [for (_ in 0...size * size) 0];
		var sizes:Array<Int> = [0];
		var stack:Array<Int> = [];
		for (start in 0...size * size)
		{
			if (group[start] != 0 || pixels.get(start * 4 + 3) == 0) continue;
			var id:Int = sizes.length;
			var count:Int = 0;
			group[start] = id;
			stack.push(start);
			while (stack.length > 0)
			{
				var at:Int = stack.pop();
				var x:Int = at % size;
				count++;
				inline function visit(next:Int)
					if (group[next] == 0 && pixels.get(next * 4 + 3) > 0)
					{
						group[next] = id;
						stack.push(next);
					}
				if (x > 0) visit(at - 1);
				if (x < size - 1) visit(at + 1);
				if (at >= size) visit(at - size);
				if (at < size * (size - 1)) visit(at + size);
			}
			sizes.push(count);
		}

		var biggest:Int = 0;
		for (count in sizes) biggest = Std.int(Math.max(biggest, count));
		for (at in 0...size * size)
			if (group[at] != 0 && sizes[group[at]] < biggest * 0.05) pixels.setInt32(at * 4, 0);
	}

	static function bounds(pixels:Bytes, size:Int):{left:Int, right:Int, top:Int, bottom:Int}
	{
		var box = {left: size, right: 0, top: size, bottom: 0};
		for (y in 0...size)
			for (x in 0...size)
				if (pixels.get((y * size + x) * 4 + 3) > 0)
				{
					if (x < box.left) box.left = x;
					if (x > box.right) box.right = x;
					if (y < box.top) box.top = y;
					if (y > box.bottom) box.bottom = y;
				}
		return box.right > box.left && box.bottom > box.top ? box : null;
	}

	/** Adds the outline and shrinks it **/
	static function finish(pixels:Bytes, size:Int, sheet:BitmapData, offset:Int, fadeOut:Bool)
	{
		var solid:Bytes = Bytes.alloc(size * size);
		var radius:Int = OUTLINE * SCALE;
		for (y in 0...size)
			for (x in 0...size)
			{
				var at:Int = y * size + x;
				if (pixels.get(at * 4 + 3) == 0) continue;
				solid.set(at, 1);

				var isBorder:Bool = x == 0 || y == 0 || x == size - 1 || y == size - 1 || pixels.get((at - 1) * 4 + 3) == 0
					|| pixels.get((at + 1) * 4 + 3) == 0 || pixels.get((at - size) * 4 + 3) == 0 || pixels.get((at + size) * 4 + 3) == 0;
				if (!isBorder) continue;
				for (dy in -radius...radius + 1)
					for (dx in -radius...radius + 1)
						if (dx * dx + dy * dy <= radius * radius && x + dx >= 0 && x + dx < size && y + dy >= 0 && y + dy < size)
							solid.set((y + dy) * size + x + dx, 1);
			}

		var total:Int = SCALE * SCALE;
		for (y in 0...SIZE)
			for (x in 0...SIZE)
			{
				var r:Int = 0, g:Int = 0, b:Int = 0, a:Int = 0;
				for (sy in 0...SCALE)
					for (sx in 0...SCALE)
					{
						var at:Int = (y * SCALE + sy) * size + x * SCALE + sx;
						if (solid.get(at) == 0) continue;
						a++;
						if (pixels.get(at * 4 + 3) == 0) continue; // The outline is black
						r += pixels.get(at * 4);
						g += pixels.get(at * 4 + 1);
						b += pixels.get(at * 4 + 2);
					}
				var alpha:Float = a / total;
				if (fadeOut) alpha *= roundFade(x / SIZE, y / SIZE);
				if (a > 0) sheet.setPixel32(offset + x, y, FlxColor.fromRGB(Std.int(r / a), Std.int(g / a), Std.int(b / a), Std.int(alpha * 255)));
			}
	}
}
#end
