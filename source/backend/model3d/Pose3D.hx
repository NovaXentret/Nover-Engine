package backend.model3d;

import haxe.ds.Vector;

/**
 * How a humanoid is standing, without depending on any skeleton in particular.
 *
 * - Turns are in degrees: [lean forward, turn to its left, lean to its right]
 * - Positions are relative to the height of the hips: [to its left, up, forward]
 * - Arms are directions, using the same order than positions. They follow the chest.
 */
class Pose3D
{
	public static final PARAMS:Array<String> = [
		'hips', 'hipsTurn', 'spine', 'neck', 'head', 'shoulderL', 'shoulderR', 'armL', 'forearmL', 'handL', 'armR', 'forearmR', 'handR', 'footL', 'footR', 'kneeL',
		'kneeR', 'fists', 'footTurnL', 'footTurnR', 'point'
	];

	public static inline final HIPS:Int = 0;
	public static inline final HIPS_TURN:Int = 3;
	public static inline final SPINE:Int = 6;
	public static inline final NECK:Int = 9;
	public static inline final HEAD:Int = 12;
	public static inline final SHOULDER_L:Int = 15;
	public static inline final SHOULDER_R:Int = 18;
	public static inline final ARM_L:Int = 21;
	public static inline final FOREARM_L:Int = 24;
	public static inline final HAND_L:Int = 27;
	public static inline final ARM_R:Int = 30;
	public static inline final FOREARM_R:Int = 33;
	public static inline final HAND_R:Int = 36;
	public static inline final FOOT_L:Int = 39;
	public static inline final FOOT_R:Int = 42;
	public static inline final KNEE_L:Int = 45;
	public static inline final KNEE_R:Int = 48;
	/** [left, right], from 0 to 1 **/
	public static inline final FISTS:Int = 51;
	public static inline final FOOT_TURN_L:Int = 54;
	public static inline final FOOT_TURN_R:Int = 57;
	/** [left, right], 1 keeps the index finger open when the hand is a fist **/
	public static inline final POINT:Int = 60;

	public var values:Vector<Float>;
	/** Weights of the face shapes, like "smile" **/
	public var face:Map<String, Float> = [];

	public function new()
	{
		values = new Vector<Float>(PARAMS.length * 3);
		for (i in 0...values.length) values[i] = 0;
		set(ARM_L, 0.35, -1, 0);
		set(FOREARM_L, 0.2, -1, 0.3);
		set(ARM_R, -0.35, -1, 0);
		set(FOREARM_R, -0.2, -1, 0.3);
		set(KNEE_L, 0.2, 0, 1);
		set(KNEE_R, -0.2, 0, 1);
	}

	public function set(at:Int, x:Float, y:Float, z:Float)
	{
		values[at] = x;
		values[at + 1] = y;
		values[at + 2] = z;
	}

	public inline function get(at:Int):Vec
		return new Vec(values[at], values[at + 1], values[at + 2]);

	public inline function turn(at:Int, amount:Float = 1):Quat
		return Quat.euler(values[at] * amount, values[at + 1] * amount, values[at + 2] * amount);

	public function copy():Pose3D
	{
		var pose:Pose3D = new Pose3D();
		for (i in 0...values.length) pose.values[i] = values[i];
		for (name => value in face) pose.face.set(name, value);
		return pose;
	}

	/** Changes only what's on the JSON **/
	public function read(json:Dynamic, faceJson:Dynamic):Pose3D
	{
		if (json != null)
			for (i => name in PARAMS)
			{
				var list:Array<Float> = Reflect.field(json, name);
				if (list == null) continue;
				for (j in 0...Std.int(Math.min(3, list.length))) values[i * 3 + j] = list[j];
			}
		if (faceJson != null)
		{
			face = [];
			for (name in Reflect.fields(faceJson)) face.set(name, Reflect.field(faceJson, name));
		}
		return this;
	}

	public function mirrored():Pose3D
	{
		var pose:Pose3D = copy();
		for (i => name in PARAMS)
		{
			var other:String = name;
			if (name.charAt(name.length - 1) == 'L') other = name.substr(0, name.length - 1) + 'R';
			else if (name.charAt(name.length - 1) == 'R') other = name.substr(0, name.length - 1) + 'L';

			var from:Int = PARAMS.indexOf(other) * 3;
			if (name == 'fists' || name == 'point') pose.set(i * 3, values[from + 1], values[from], 0);
			else if (isTurn(name)) pose.set(i * 3, values[from], -values[from + 1], -values[from + 2]);
			else pose.set(i * 3, -values[from], values[from + 1], values[from + 2]);
		}
		return pose;
	}

	static function isTurn(name:String):Bool
		return switch (name)
		{
			case 'hipsTurn', 'spine', 'neck', 'head', 'shoulderL', 'shoulderR', 'handL', 'handR', 'footTurnL', 'footTurnR': true;
			default: false;
		}

	/** `amount` can go over 1 to exaggerate the pose **/
	public static function lerp(a:Pose3D, b:Pose3D, amount:Float):Pose3D
	{
		var pose:Pose3D = new Pose3D();
		for (i in 0...pose.values.length) pose.values[i] = a.values[i] + (b.values[i] - a.values[i]) * amount;

		var faceAmount:Float = Math.max(0, Math.min(1, amount));
		for (name => value in a.face) pose.face.set(name, value * (1 - faceAmount));
		for (name => value in b.face) pose.face.set(name, (pose.face.exists(name) ? pose.face.get(name) : 0) + value * faceAmount);
		return pose;
	}
}
