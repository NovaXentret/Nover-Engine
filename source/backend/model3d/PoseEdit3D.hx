package backend.model3d;

/** What changes at a certain moment of an animation **/
typedef PoseEditKey =
{
	/** Seconds **/
	var time:Float;
	/**
	 * Degrees that each bone turns on top of the animation: {"armL": [lean forward, turn to its left, lean to its right]}.
	 * They can be body parts, or names of bones. It can also have "bodyMove" (to its left, up, forward), "fistL" and "fistR" (from 0 to 1).
	 */
	@:optional var bones:Dynamic;
	/** Weight of each blendshape, instead of the one that the animation uses **/
	@:optional var face:Dynamic;
}

/** Changes to an animation, made with the 3D Character Editor. They're on "edits", inside of "model3D". **/
typedef PoseEditData =
{
	/** Seconds, if it isn't the same as the original **/
	@:optional var length:Null<Float>;
	@:optional var keys:Array<PoseEditKey>;
}

/** The values of one bone or blendshape. It stays on the first one before that key, and on the last one after it. **/
class PoseTrack
{
	public var times(default, null):Array<Float> = [];
	public var values(default, null):Array<Array<Float>> = [];

	// Set by `find`
	public var from(default, null):Array<Float>;
	public var to(default, null):Array<Float>;
	public var mix(default, null):Float = 0;

	public function new() {}

	public function find(time:Float)
	{
		var i:Int = times.length - 1;
		while (i > 0 && times[i] > time) i--;
		from = to = values[i];
		mix = 0;
		if (i >= times.length - 1 || time <= times[i]) return;

		to = values[i + 1];
		var t:Float = (time - times[i]) / Math.max(0.0001, times[i + 1] - times[i]);
		mix = t * t * (3 - 2 * t);
	}

	public inline function get(i:Int):Float
		return from[i] + (to[i] - from[i]) * mix;
}

#if cpp
/** Moves bones and blendshapes on top of an animation **/
class PoseEdit3D
{
	public static inline final MOVE:String = 'bodyMove';
	public static inline final FIST_L:String = 'fistL';
	public static inline final FIST_R:String = 'fistR';

	public var length(default, null):Null<Float>;
	/** If the blink is part of the edit, so the automatic one shouldn't happen **/
	public var usesBlink(default, null):Bool = false;
	public var isEmpty(default, null):Bool = true;

	var bones:Map<String, PoseTrack> = [];
	var shapes:Map<Int, PoseTrack> = [];
	/** The track of each node, or `null` **/
	var turns:Array<PoseTrack> = [];
	var hasBones:Bool = false;
	// How much every node has turned, `null` if it's where the animation left it
	var changes:Array<Quat>;
	var before:Array<Vec>;

	public function new(data:PoseEditData, rig:Rig3D, face:Face3D, morphs:Array<String>)
	{
		length = data.length;
		turns = [for (_ in rig.names) null];
		changes = [for (_ in rig.names) null];
		before = [for (_ in rig.names) null];

		var keys:Array<PoseEditKey> = data.keys != null ? data.keys.copy() : [];
		keys.sort((a, b) -> a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
		for (key in keys)
		{
			if (key.bones != null)
				for (name in Reflect.fields(key.bones))
				{
					var value:Array<Float> = Reflect.field(key.bones, name);
					var size:Int = name == FIST_L || name == FIST_R ? 1 : 3;
					if (value == null || value.length < size) continue;
					if (!bones.exists(name)) bones.set(name, new PoseTrack());
					bones.get(name).times.push(key.time);
					bones.get(name).values.push(value);
					hasBones = true;
				}
			if (key.face != null)
				for (name in Reflect.fields(key.face))
				{
					var id:Int = morphs.indexOf(name);
					var ids:Array<Int> = id >= 0 ? [id] : face.get(name);
					for (id in ids)
					{
						if (!shapes.exists(id)) shapes.set(id, new PoseTrack());
						shapes.get(id).times.push(key.time);
						shapes.get(id).values.push([Reflect.field(key.face, name)]);
					}
				}
		}
		for (name => track in bones)
		{
			var node:Int = rig.findNode(name);
			if (node >= 0) turns[node] = track;
		}
		for (id in face.get('blink')) if (shapes.exists(id)) usesBlink = true;
		isEmpty = !hasBones && !shapes.iterator().hasNext();
	}

	/** The value of a bone at a certain time, or `null` if it doesn't change **/
	public function valueOf(name:String, time:Float):Array<Float>
	{
		var track:PoseTrack = bones.get(name);
		if (track == null) return null;
		track.find(time);
		if (track.from.length < 3) return [track.get(0)];
		if (name == MOVE) return [for (i in 0...3) track.get(i)];
		return turnOf(track).toEuler();
	}

	public function hasBone(name:String):Bool
		return bones.exists(name);

	public function hasShape(id:Int):Bool
		return shapes.exists(id);

	static function turnOf(track:PoseTrack):Quat
	{
		var from:Quat = Quat.euler(track.from[0], track.from[1], track.from[2]);
		if (track.mix == 0) return from;
		return Quat.lerp(from, Quat.euler(track.to[0], track.to[1], track.to[2]), track.mix);
	}

	/** Call it after the animation moved the bones **/
	public function applyBones(rig:Rig3D, time:Float)
	{
		if (!hasBones) return;

		var move:PoseTrack = bones.get(MOVE);
		var fists:Array<PoseTrack> = [bones.get(FIST_L), bones.get(FIST_R)];
		var hips:Int = rig.isHumanoid ? rig.parts.get('hips') : -1;
		for (i in 0...turns.length)
		{
			var parent:Int = rig.parents[i];
			var change:Quat = parent >= 0 ? changes[parent] : null;
			before[i] = rig.positions[i];
			changes[i] = null;

			if (change != null)
			{
				rig.positions[i] = rig.positions[parent].add(change.rotate(before[i].sub(before[parent])));
				rig.rotations[i] = change * rig.rotations[i];
			}
			if (move != null && (hips >= 0 ? i == hips : parent < 0))
			{
				move.find(time);
				rig.positions[i] = rig.positions[i].add(new Vec(move.get(0), move.get(1), move.get(2)).scale(rig.moveScale()));
				if (change == null) change = new Quat();
			}

			var turn:Quat = null;
			if (turns[i] != null)
			{
				turns[i].find(time);
				turn = turnOf(turns[i]);
			}
			var side:Int = rig.fingerSide(i);
			if (side >= 0 && fists[side] != null)
			{
				fists[side].find(time);
				var fist:Quat = rig.fistTurn(i, fists[side].get(0));
				turn = turn != null ? turn * fist : fist;
			}
			if (turn != null)
			{
				// Uses the directions of the bone that it's attached to
				var base:Quat = parent >= 0 ? rig.rotations[parent] : new Quat();
				var extra:Quat = base * turn * base.inverse();
				rig.rotations[i] = extra * rig.rotations[i];
				change = change != null ? extra * change : extra;
			}
			changes[i] = change;
		}
	}

	public function applyFace(weights:Array<Float>, time:Float)
	{
		for (id => track in shapes)
		{
			track.find(time);
			weights[id] = track.get(0);
		}
	}
}
#end
