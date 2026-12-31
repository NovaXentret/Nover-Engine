package backend.model3d;

#if cpp
import backend.model3d.Animator3D.AnimationSource;
import backend.model3d.PoseEdit3D.PoseEditData;
import objects.Character.AnimArray;
import haxe.io.Path;
import flixel.graphics.FlxGraphic;
import openfl.utils.AssetType;

/** "model3D" on the JSON of a character. Everything but `file` is optional. **/
typedef ModelData =
{
	/** Path of the model inside of the "models" folder, like "ignis/ignis.fbx" **/
	var file:String;
	/** Height on the screen, in pixels **/
	@:optional var height:Null<Float>;
	/** Degrees between looking at the camera and looking to the side **/
	@:optional var angle:Null<Float>;
	/** Extra rotation, for models that weren't exported facing forward **/
	@:optional var rotation:Null<Float>;
	/** How much the head turns to look at the camera, from 0 to 1 **/
	@:optional var look_at_camera:Null<Float>;
	/** Degrees to lower the wings, if it has any **/
	@:optional var wings_down:Null<Float>;
	/** How the tail, hair, ears, wings, etc. move: {"tail": {"pull": 0.3}}, check `PhysBones` **/
	@:optional var physics:Dynamic;
	@:optional var camera_pitch:Null<Float>;
	/** How far the camera is, compared to the height of the model **/
	@:optional var camera_distance:Null<Float>;

	@:optional var brightness:Null<Float>;
	/** Light that hits everything, light that comes from the front, and light on the borders **/
	@:optional var ambient:Null<Float>;
	@:optional var light:Null<Float>;
	@:optional var rim:Null<Float>;

	/** Pixel stages turn models into pixels, unless this is true **/
	@:optional var pixel_ready:Null<Bool>;
	/** Size of those pixels, the ones of the stages are 6 **/
	@:optional var pixel_size:Null<Float>;

	/** Name of a file on "data/animations3D" **/
	@:optional var animation_set:String;
	/** Another model to sit on, like "speaker/speaker.fbx", and its height compared to the one of the character **/
	@:optional var seat:String;
	@:optional var seat_height:Null<Float>;
	/** Seconds that it takes to go from an animation to another **/
	@:optional var blend_time:Null<Float>;
	@:optional var auto_blink:Null<Bool>;
	/** Meshes or materials that glow on dark stages, for eyes that aren't found automatically **/
	@:optional var glow:Array<String>;
	/** Meshes or materials that shouldn't be visible **/
	@:optional var hide:Array<String>;
	/** Blendshapes that always stay on, with their weight **/
	@:optional var shapes:Dynamic;
	/** For the bones and expressions that aren't found automatically: {"armL": "BoneName"} and {"aa": "ShapeName"} **/
	@:optional var bones:Dynamic;
	@:optional var face:Dynamic;
	/** Changes to the animations, by name. Made with the 3D Character Editor, check `PoseEditData`. **/
	@:optional var edits:Dynamic;
	/** Another character that's part of this one, and does the "-alt" animations (like the parents from week 5) **/
	@:optional var partner:PartnerData;
}

typedef PartnerData =
{
	/** Name of its character file **/
	var character:String;
	/** Pixels from the main one **/
	@:optional var position:Array<Float>;
	/** The partner is behind the main one, unless this is true **/
	@:optional var in_front:Null<Bool>;
}

/** A model that's ready to be used by a sprite: loads it, chooses its size and plays its animations. **/
class ModelActor
{
	/** Frames per second that make the animations play at their normal speed **/
	public static inline final FPS:Int = 24;

	public var data(default, null):ModelData;
	public var model(default, null):Model3D;
	public var view(default, null):ModelView;
	public var animator(default, null):Animator3D;
	public var graphic(default, null):FlxGraphic;

	/** Size without counting arms, tails, etc. The image is bigger, and starts at `-marginX, -marginY`. **/
	public var bodyWidth(default, null):Float;
	public var bodyHeight(default, null):Float;
	public var marginX(default, null):Float;
	public var marginY(default, null):Float;

	var sources:Map<String, AnimationSource> = [];
	var current:AnimationSource;
	var clock:Float = 0;
	/** Slow motion: the animations don't follow the song while this isn't 1. `elapsed` has to be slower too. **/
	public var speed:Float = 1;
	var lastSongPosition:Float = 0;

	/** Returns `null` if the model couldn't be loaded. The image can have a fixed size, instead of the one that the character needs. **/
	public static function load(data:ModelData, smooth:Bool = true, ?imageWidth:Int, ?imageHeight:Int):ModelActor
	{
		var model:Model3D = openModel(data.file);
		return model != null ? new ModelActor(model, data, smooth, imageWidth, imageHeight) : null;
	}

	/** The path is like the one of `ModelData`. Call `release` on it later. **/
	public static function openModel(file:String):Model3D
	{
		listenToStates();
		return Model3D.get(findFile(file));
	}

	public static function findFile(file:String):String
	{
		if (file == null) file = '';
		file = file.trim().replace('\\', '/');
		if (file.startsWith('models/')) file = file.substr(7);
		if (Path.extension(file) == '') file += '.fbx';
		return Paths.getPath('models/$file', AssetType.BINARY);
	}

	static var listening:Bool = false;
	static function listenToStates()
	{
		if (listening) return;
		listening = true;
		// Keeps the models between songs and restarts
		FlxG.signals.postStateSwitch.add(function()
		{
			if (!Std.isOfType(FlxG.state, LoadingState)) Model3D.clearUnused();
		});
	}

	static function toMap<T>(json:Dynamic):Map<String, T>
	{
		if (json == null) return null;
		return [for (key in Reflect.fields(json)) key => Reflect.field(json, key)];
	}

	static inline function either(value:Null<Float>, other:Float):Float
		return value != null ? value : other;

	function new(model:Model3D, data:ModelData, smooth:Bool, ?imageWidth:Int, ?imageHeight:Int)
	{
		this.model = model;
		this.data = data;

		var hidden:Array<String> = data.hide != null ? data.hide : [];
		var bottom:Float = Math.POSITIVE_INFINITY;
		var top:Float = Math.NEGATIVE_INFINITY;
		var radius:Float = 0;
		for (chunk in model.chunks)
		{
			if (hidden.contains(chunk.mesh) || hidden.contains(chunk.material)) continue;
			bottom = Math.min(bottom, NativeModel.chunkBounds(model.id, chunk.id, 1, 0));
			top = Math.max(top, NativeModel.chunkBounds(model.id, chunk.id, 1, 1));
			for (axis in [0, 2])
				for (side in 0...2) radius = Math.max(radius, Math.abs(NativeModel.chunkBounds(model.id, chunk.id, axis, side)));
		}
		// Things that go through the ground (like feet) shouldn't change where it is
		if (bottom > -0.2 * top && bottom < 0) bottom = 0;
		if (!(top - bottom > 0.0001))
		{
			bottom = 0;
			top = 1;
		}

		bodyHeight = Math.max(16, either(data.height, 700));
		bodyWidth = Math.round(bodyHeight * 0.5);
		var pixelsPerMeter:Float = bodyHeight / (top - bottom);
		var half:Float = Math.max(bodyHeight * 0.75, Math.min(bodyHeight * 1.6, radius * pixelsPerMeter * 1.2));
		var width:Int = Std.int(Math.min(2000, half * 2));
		var height:Int = Std.int(Math.min(2000, bodyHeight * 1.6));
		if (imageWidth != null)
		{
			width = imageWidth;
			height = imageHeight;
		}
		marginX = (width - bodyWidth) / 2;
		marginY = bodyHeight * 0.27;

		view = new ModelView(model, width, height, smooth);
		view.pixelsPerMeter = pixelsPerMeter;
		view.groundY = marginY + bodyHeight + bottom * pixelsPerMeter;
		view.cameraDistance = either(data.camera_distance, 4.5) * (top - bottom);
		view.cameraPitch = either(data.camera_pitch, 4);
		view.brightness = either(data.brightness, 1);
		view.ambient = either(data.ambient, view.ambient);
		view.light = either(data.light, view.light);
		view.rim = either(data.rim, view.rim);
		view.hidden = hidden;
		view.glowing = data.glow;

		animator = new Animator3D(model, view, toMap(data.bones), toMap(data.face));
		animator.blendTime = either(data.blend_time, animator.blendTime);
		animator.rig.lookAmount = either(data.look_at_camera, 0);
		animator.rig.wingsDown = either(data.wings_down, 0);
		if (data.physics != null) animator.rig.physics.setup(data.physics);
		animator.autoBlink = data.auto_blink != false;
		if (data.shapes != null)
			for (name in Reflect.fields(data.shapes))
				for (id in animator.face.get(name)) animator.fixedMorphs.set(id, Reflect.field(data.shapes, name));

		var set:String = data.animation_set != null ? data.animation_set : 'default';
		animator.set = AnimationSet3D.open(set);
		if (animator.set == null && set != 'default') animator.set = AnimationSet3D.open('default');

		if (data.seat != null)
		{
			var seat:Model3D = Model3D.get(findFile(data.seat));
			if (seat != null) view.setSeat(seat, either(data.seat_height, 0.45) * (top - bottom));
		}

		graphic = FlxGraphic.fromBitmapData(view.bitmap, false, null, false);
		graphic.persist = true;
		view.render(); // Sends everything to the GPU now, instead of doing it in the middle of a song
	}

	/**
	 * Gets an animation ready. `source` can be:
	 * - The name of one of the Engine Defaults, or of an animation inside of the model
	 * - One from another animation set, like "fluid:firstDeath"
	 * - Another file, like "dance.fbx" or "dance.fbx:Name of the animation"
	 *
	 * Returns how many frames it has, or 0 if it wasn't found.
	 */
	public function addAnimation(name:String, source:String):Int
	{
		var file:String = null;
		var clip:String = source;
		var at:Int = source.toLowerCase().indexOf('.fbx');
		if (at >= 0)
		{
			file = source.substr(0, at + 4);
			clip = source.substr(at + 5);
			var near:String = findFile(Path.directory(data.file) + '/$file');
			file = NativeFileSystem.exists(near) ? near : findFile(file);
		}

		var found:AnimationSource = animator.find(clip, file);
		var colon:Int = source.indexOf(':');
		if (found == null && file == null && colon > 0 && animator.rig.isHumanoid) found = animator.findInOtherSet(source.substr(0, colon), source.substr(colon + 1));
		if (found == null) return 0;
		sources.set(name, found);
		lengths.set(name, found.length);
		updateEdit(name);
		return Math.ceil(found.length * FPS) + 1;
	}

	/** Seconds of the animations before being edited **/
	var lengths:Map<String, Float> = [];

	/** Call it after changing the edit of an animation **/
	public function updateEdit(name:String)
	{
		var source:AnimationSource = sources.get(name);
		if (source == null) return;

		var edit:PoseEditData = data.edits != null ? Reflect.field(data.edits, name) : null;
		source.edit = edit != null ? new PoseEdit3D(edit, animator.rig, animator.face, model.morphs) : null;
		source.length = edit != null && edit.length != null && edit.length > 0 ? edit.length : lengths.get(name);
	}

	/** Every animation of the animation set **/
	public function defaultAnimations():Array<AnimArray>
	{
		if (animator.set == null) return [];

		// JSONs don't keep an order, and the Character Editor starts on the first one
		var order:Array<String> = ['idle', 'danceLeft', 'danceRight', 'singLEFT', 'singDOWN', 'singUP', 'singRIGHT', 'singLEFTmiss', 'singDOWNmiss', 'singUPmiss', 'singRIGHTmiss', 'hey', 'firstDeath', 'deathLoop', 'deathConfirm'];
		var names:Array<String> = animator.set.names.copy();
		for (clip in animator.setClips())
			if (!names.contains(clip)) names.push(clip);
		names.sort(function(a:String, b:String)
		{
			var first:Int = order.contains(a) ? order.indexOf(a) : order.length;
			var second:Int = order.contains(b) ? order.indexOf(b) : order.length;
			return first != second ? first - second : Reflect.compare(a, b);
		});
		return [
			for (name in names)
				{anim: name, name: name, fps: FPS, loop: animator.set.get(name)?.loop == true, indices: [], offsets: [0, 0]}
		];
	}

	/** Changes some animations to one from another set. Returns `false` if this model can't use it. **/
	public function replaceAnimations(names:Array<String>, set:String, clip:String):Bool
	{
		var found:AnimationSource = animator.rig.isHumanoid ? animator.findInOtherSet(set, clip) : null;
		if (found == null) return false;
		for (name in names) sources.set(name, found);
		return true;
	}

	/** Adds an animation from another set. Returns how many frames it has, or 0 if this model can't use it. **/
	public function addFromSet(name:String, set:AnimationSet3D, clip:String):Int
	{
		var pose = set.get(clip);
		if (pose == null || !animator.rig.isHumanoid) return 0;
		sources.set(name, {length: pose.length, pose: pose});
		lengths.set(name, pose.length);
		updateEdit(name);
		return Math.ceil(pose.length * FPS) + 1;
	}

	/** Makes an animation look like another one that was already added. Returns how many frames it has. **/
	public function copyAnimation(name:String, from:String):Int
	{
		if (!sources.exists(from)) return 0;
		sources.set(name, sources.get(from));
		lengths.set(name, lengths.get(from));
		return Math.ceil(lengths.get(from) * FPS) + 1;
	}

	/** `lookingLeft` only matters if the animation is from a set with "mirror_player" **/
	public function startAnimation(name:String, lookingLeft:Bool = false)
	{
		if (!sources.exists(name)) return;
		current = sources.get(name);
		var mirrored:Bool = lookingLeft && current.mirrorsPlayer == true;
		if (mirrored)
		{
			var other:AnimationSource = sources.get(otherSide(name));
			if (other != null && other.mirrorsPlayer == true) current = other;
		}
		animator.start(current, mirrored);
	}

	/** "singLEFT-alt" is "singRIGHT-alt" **/
	static function otherSide(name:String):String
	{
		if (name.contains('LEFT')) return name.replace('LEFT', 'RIGHT');
		return name.replace('RIGHT', 'LEFT');
	}

	/** Smaller than the pixels of the stages, because the faces of the models would lose their details **/
	public static inline final PIXEL_SIZE:Float = 3;

	/** `scale` is the one of the sprite, the pixels have the same size on the screen with any scale **/
	public function setPixelated(pixelated:Bool, scale:Float)
		view.pixelSize = pixelated && data.pixel_ready != true ? either(data.pixel_size, PIXEL_SIZE) / Math.max(0.05, Math.abs(scale)) : 0;

	/** After a song, while it goes to the next state **/
	static function isLeavingSong():Bool
	{
		var game = states.PlayState.instance;
		return game != null && game.transitioning && FlxG.state == game;
	}

	/** Moves the model to the frame that the sprite is on, and draws it **/
	public function update(sprite:FlxSprite, elapsed:Float)
	{
		// Follows the song, unless there isn't one playing
		if (isLeavingSong()) {} // Stays still
		else if (speed == 1 && Conductor.songPosition != lastSongPosition)
		{
			lastSongPosition = Conductor.songPosition;
			clock = Conductor.getBeat(Conductor.songPosition);
		}
		else clock += elapsed * Conductor.bpm / 60;

		var time:Float = 0;
		var anim = sprite.animation.curAnim;
		if (anim != null)
		{
			var frame:Float = anim.curFrame;
			@:privateAccess
			if (!anim.finished && !anim.paused && anim.frameDuration > 0) frame += Math.min(1, anim._frameTimer / anim.frameDuration);
			time = frame / FPS;
			if (current != null) time = Math.min(time, current.length);
		}
		animator.rig.cameraYaw = animator.mirrored ? -view.yaw : view.yaw; // It gets mirrored after looking at the camera
		animator.rig.physics.setWind(Wind.x, Wind.y, Wind.flutter, view.yaw);
		animator.update(time, clock, elapsed);
		view.beat = clock;
		view.render();
	}

	public function dispose()
	{
		animator.dispose();
		sources = [];
		current = null;
		graphic = null;
	}
}
#end
