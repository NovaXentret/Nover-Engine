package backend.model3d;

#if cpp
import haxe.io.Bytes;
import haxe.io.Path;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;
import openfl.display.BitmapData;
import openfl.display3D.Context3D;
import openfl.display3D.IndexBuffer3D;
import openfl.display3D.VertexBuffer3D;
import openfl.display3D.textures.RectangleTexture;
import openfl.geom.Matrix;
import sys.FileSystem;

typedef ModelChunk =
{
	var id:Int;
	var mesh:String;
	var material:String;
	var texture:Int;
	var color:Array<Float>;
	var vertices:VertexBuffer3D;
	var indices:IndexBuffer3D;
	var data:Bytes;
	var view:Float32Array;
	/** Which view has its vertices on the GPU **/
	@:optional var owner:Dynamic;
}

/** An FBX file. It's shared by everything that uses the same file, get one with `Model3D.get` and give it back with `release`. **/
class Model3D
{
	/** Bigger textures than this get shrunk, 4K ones use way too much memory for something this small on screen **/
	public static var maxTextureSize:Int = 2048;

	static var loaded:Map<String, Model3D> = [];

	public var path(default, null):String;
	public var id(default, null):Int;
	public var nodes(default, null):Array<String>;
	public var parents(default, null):Array<Int>;
	public var positions(default, null):Array<Vec>;
	public var morphs(default, null):Array<String>;
	public var morphDefaults(default, null):Array<Float>;
	public var clips(default, null):Array<String>;
	public var chunks(default, null):Array<ModelChunk> = [];
	public var textures(default, null):Array<RectangleTexture> = [];

	var users:Int = 0;

	/** Returns `null` if the file couldn't be loaded. The path has to be complete, like "assets/shared/models/a.fbx". **/
	public static function get(path:String, onlyAnimations:Bool = false):Model3D
	{
		var key:String = onlyAnimations ? '$path|anims' : path;
		var model:Model3D = loaded.get(key);
		if (model == null)
		{
			var id:Int = NativeModel.load(path, onlyAnimations);
			if (id < 0)
			{
				trace('Could not load model "$path": ' + NativeModel.error());
				return null;
			}
			model = new Model3D(path, id);
			loaded.set(key, model);
		}
		model.users++;
		return model;
	}

	/** The model stays loaded until `clearUnused` is called, in case that it's needed again soon **/
	public function release()
		users--;

	public static function clearUnused()
	{
		for (key in [for (key in loaded.keys()) key])
			if (loaded.get(key).users < 1)
			{
				loaded.get(key).dispose();
				loaded.remove(key);
			}
	}

	function new(path:String, id:Int)
	{
		this.path = path;
		this.id = id;

		var count:Int = NativeModel.count(id, NativeModel.NODES);
		nodes = [for (i in 0...count) NativeModel.name(id, NativeModel.NODES, i)];
		parents = [for (i in 0...count) NativeModel.nodeParent(id, i)];
		positions = [for (i in 0...count) new Vec(NativeModel.nodePos(id, i, 0), NativeModel.nodePos(id, i, 1), NativeModel.nodePos(id, i, 2))];

		count = NativeModel.count(id, NativeModel.MORPHS);
		morphs = [for (i in 0...count) NativeModel.name(id, NativeModel.MORPHS, i)];
		morphDefaults = [for (i in 0...count) NativeModel.morphDefault(id, i)];
		clips = [for (i in 0...NativeModel.count(id, NativeModel.CLIPS)) NativeModel.name(id, NativeModel.CLIPS, i)];

		for (i in 0...NativeModel.count(id, NativeModel.CHUNKS))
		{
			var data:Bytes = Bytes.alloc(NativeModel.chunkVertices(id, i) * 32);
			chunks.push({
				id: i,
				mesh: NativeModel.name(id, NativeModel.CHUNKS, i),
				material: NativeModel.name(id, NativeModel.MATERIALS, i),
				texture: NativeModel.chunkTexture(id, i),
				color: [for (c in 0...4) NativeModel.chunkColor(id, i, c)],
				vertices: null,
				indices: null,
				data: data,
				view: new Float32Array(data)
			});
		}
	}

	/** Sends everything that doesn't change to the GPU **/
	public function upload(context:Context3D)
	{
		if (chunks.length < 1 || chunks[0].vertices != null) return;

		for (i in 0...NativeModel.count(id, NativeModel.TEXTURES))
		{
			var texture:RectangleTexture = null;
			var name:String = NativeModel.name(id, NativeModel.TEXTURES, i);
			var bitmap:BitmapData = loadTexture(name, i);
			if (bitmap != null)
			{
				var scale:Float = Math.min(1, maxTextureSize / Math.max(bitmap.width, bitmap.height));
				if (scale < 1)
				{
					var small:BitmapData = new BitmapData(Std.int(bitmap.width * scale), Std.int(bitmap.height * scale), true, 0);
					small.draw(bitmap, new Matrix(scale, 0, 0, scale), null, null, null, true);
					bitmap.dispose();
					bitmap = small;
				}
				texture = context.createRectangleTexture(bitmap.width, bitmap.height, BGRA, false);
				texture.uploadFromBitmapData(bitmap);
				bitmap.dispose();
			}
			else trace('Texture "$name" of the model "$path" is missing!');
			textures.push(texture);
		}
		NativeModel.freeTextures(id);

		for (chunk in chunks)
		{
			var count:Int = NativeModel.chunkIndices(id, chunk.id);
			var bytes:Bytes = Bytes.alloc(count * 2);
			NativeModel.copyIndices(id, chunk.id, bytes);
			chunk.indices = context.createIndexBuffer(count);
			chunk.indices.uploadFromTypedArray(new UInt16Array(bytes));
			chunk.vertices = context.createVertexBuffer(Std.int(chunk.data.length / 32), 8, DYNAMIC_DRAW);
		}
	}

	/** Images next to the model win over the ones inside of it, so they can be edited without exporting it again **/
	function loadTexture(name:String, index:Int):BitmapData
	{
		var folder:String = Path.directory(path);
		// "ignis.fbx" uses the "ignis" folder first, so models on the same folder can have textures with the same name
		var own:String = Path.withoutExtension(Path.withoutDirectory(path));
		for (sub in ['$own/', '', 'textures/', 'Textures/'])
		{
			var file:String = '$folder/$sub' + Path.withoutDirectory(name);
			if (name.length > 0 && FileSystem.exists(file) && !FileSystem.isDirectory(file))
			{
				var bitmap:BitmapData = BitmapData.fromFile(file);
				if (bitmap != null) return bitmap;
			}
		}

		var bytes:Bytes = NativeModel.textureFile(id, index);
		return bytes != null ? BitmapData.fromBytes(bytes) : null;
	}

	function dispose()
	{
		for (texture in textures)
			if (texture != null) texture.dispose();
		for (chunk in chunks)
			if (chunk.vertices != null)
			{
				chunk.vertices.dispose();
				chunk.indices.dispose();
			}
		textures = [];
		chunks = [];
		NativeModel.free(id);
	}
}
#end
