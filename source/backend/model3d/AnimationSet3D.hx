package backend.model3d;

#if !macro
import haxe.Json;
#end

typedef PoseKey =
{
	var time:Float;
	var pose:Pose3D;
}

typedef PoseAnimation =
{
	var name:String;
	/** Seconds **/
	var length:Float;
	var loop:Bool;
	var keys:Array<PoseKey>;
	/** How much it bounces with the music **/
	var bounce:Float;
	/** If it isn't 0, the animation loops along with the music and takes this many beats **/
	var beats:Float;
	/** How exaggerated the pose is when it starts **/
	var pop:Float;
	var base:Pose3D;
	/** The movement is on the JSON, instead of on the FBX of the set **/
	var hasPose:Bool;
	/** Same speed between keys, instead of stopping a bit on each one **/
	@:optional var linear:Bool;
}

/**
 * Animations that work on any humanoid. They're on "data/animations3D", with two files:
 * - An FBX with the movement (its "file"), where each animation has its own name.
 * - A JSON with everything else: expressions, if they loop, and how much they bounce with the music. It can also have simple
 *   poses for animations that aren't on the FBX.
 */
class AnimationSet3D
{
	/** Path of the FBX, or `null` **/
	public var file(default, null):String = null;
	public var names(default, null):Array<String> = [];
	/** Characters that look to the left do everything mirrored, so their left animations are the right ones of the set **/
	public var mirrorsPlayer(default, null):Bool = false;
	var animations:Map<String, PoseAnimation> = [];

	public function new(json:Dynamic)
	{
		var list:Dynamic = json.animations;
		mirrorsPlayer = json.mirror_player == true;
		for (name in Reflect.fields(list)) load(name, list);
		names = [for (name in Reflect.fields(list)) name];
	}

	#if cpp
	/** Loads "data/animations3D/name.json" **/
	public static function open(name:String):AnimationSet3D
	{
		try
		{
			var json:Dynamic = Json.parse(NativeFileSystem.getContent(Paths.getPath('data/animations3D/$name.json', TEXT)));
			var set:AnimationSet3D = new AnimationSet3D(json);
			if (json.file != null) set.file = Paths.getPath('data/animations3D/' + json.file, BINARY);
			return set;
		}
		catch (e:Dynamic) trace('Could not load the 3D animations "$name": $e');
		return null;
	}
	#end

	public function get(name:String):PoseAnimation
		return animations.get(name);

	function load(name:String, list:Dynamic, depth:Int = 0):PoseAnimation
	{
		if (animations.exists(name)) return animations.get(name);
		var json:Dynamic = Reflect.field(list, name);
		if (json == null || depth > 8) return null;

		var anim:PoseAnimation;
		if (json.mirror != null) // The same animation, but to the other side
		{
			var other:PoseAnimation = load(json.mirror, list, depth + 1);
			if (other == null) return null;
			anim = {
				name: name,
				length: other.length,
				loop: other.loop,
				bounce: other.bounce,
				beats: other.beats,
				pop: other.pop,
				base: other.base.mirrored(),
				hasPose: other.hasPose,
				linear: other.linear,
				keys: [for (key in other.keys) {time: key.time, pose: key.pose.mirrored()}]
			};
			if (json.face != null)
				for (key in anim.keys) key.pose.read(null, json.face);
		}
		else
		{
			var base:Pose3D = new Pose3D();
			if (json.base != null)
			{
				var other:PoseAnimation = load(json.base, list, depth + 1);
				if (other != null) base = other.keys[0].pose;
			}

			var pose:Pose3D = base.copy().read(json.pose, json.face);
			anim = {
				name: name,
				length: json.length != null ? json.length : 0.5,
				loop: json.loop == true,
				bounce: json.bounce != null ? json.bounce : 0,
				beats: json.beats != null ? json.beats : 0,
				pop: json.pop != null ? json.pop : 0,
				base: base,
				hasPose: json.pose != null,
				linear: json.linear == true,
				keys: [{time: 0.0, pose: pose}]
			};
			if (json.keys != null)
			{
				var keys:Array<Dynamic> = json.keys;
				for (key in keys)
				{
					if (key.pose != null) anim.hasPose = true;
					pose = pose.copy().read(key.pose, key.face);
					anim.keys.push({time: key.time, pose: pose});
				}
			}
		}
		animations.set(name, anim);
		return anim;
	}

	/** Pose at a certain time. `beat` makes it bounce, a whole number is right when the beat hits. **/
	public static function sample(anim:PoseAnimation, time:Float, beat:Float):Pose3D
	{
		var pose:Pose3D = null;
		var i:Int = anim.keys.length - 1;
		while (i > 0 && anim.keys[i].time > time) i--;
		if (i >= anim.keys.length - 1) pose = anim.keys[i].pose.copy();
		else
		{
			var from:PoseKey = anim.keys[i];
			var to:PoseKey = anim.keys[i + 1];
			var amount:Float = Math.max(0, Math.min(1, (time - from.time) / Math.max(0.001, to.time - from.time)));
			pose = Pose3D.lerp(from.pose, to.pose, anim.linear == true ? amount : smooth(amount));
		}

		if (anim.pop != 0) pose = Pose3D.lerp(anim.base, pose, 1 + anim.pop * Math.exp(-time * 11) * Math.cos(time * 22));

		if (anim.bounce != 0)
		{
			var down:Float = down(beat) * anim.bounce;
			var headDown:Float = AnimationSet3D.down(beat - 0.08) * anim.bounce;
			var side:Float = side(beat) * anim.bounce;
			var v = pose.values;
			v[Pose3D.HIPS] += side * 0.022;
			v[Pose3D.HIPS + 1] -= down * 0.05;
			v[Pose3D.HIPS_TURN + 2] += side * 2.5;
			v[Pose3D.SPINE] += down * 6;
			v[Pose3D.SPINE + 1] += side * 4;
			v[Pose3D.SPINE + 2] -= side * 3.5;
			v[Pose3D.HEAD] += headDown * 9 - 2 * anim.bounce;
			v[Pose3D.HEAD + 2] += side * 3;
			for (arm in [Pose3D.ARM_L, Pose3D.ARM_R]) v[arm + 2] -= down * 0.12;
			for (arm in [Pose3D.FOREARM_L, Pose3D.FOREARM_R]) v[arm + 1] -= down * 0.3;
		}
		return pose;
	}

	/** Quickly goes from 0 to 1 when the beat hits, then slowly goes back **/
	public static function down(beat:Float):Float
	{
		var p:Float = beat - Math.floor(beat);
		return p < 0.2 ? smooth(p / 0.2) : 1 - smooth((p - 0.2) / 0.8);
	}

	/** From -1 to 1, changes sides on every beat **/
	public static function side(beat:Float):Float
		return Math.sin((beat + 0.25) * Math.PI);

	static inline function smooth(t:Float):Float
	{
		t = Math.max(0, Math.min(1, t));
		return t * t * (3 - 2 * t);
	}
}
