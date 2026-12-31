package backend.model3d;

#if cpp
import backend.model3d.AnimationSet3D.PoseAnimation;
import haxe.io.Bytes;

typedef AnimationSource =
{
	/** Seconds **/
	var length:Float;
	/** A clip from a file, a pose from the animation set, or both: then the pose only has the expressions **/
	@:optional var pose:PoseAnimation;
	@:optional var clip:Int;
	/** Gets mirrored when the character is looking to the left **/
	@:optional var mirrorsPlayer:Bool;
	/** Goes on top of the animation **/
	@:optional var edit:PoseEdit3D;
	@:optional var file:Model3D;
	@:optional var rig:Rig3D;
	@:optional var nodes:Bytes;
	@:optional var morphs:Bytes;
}

/** Plays animations on a model **/
class Animator3D
{
	public var model(default, null):Model3D;
	public var view(default, null):ModelView;
	public var rig(default, null):Rig3D;
	public var face(default, null):Face3D;
	public var set:AnimationSet3D;

	/** Blendshapes that always stay like this, like the ones for hiding clothes **/
	public var fixedMorphs:Map<Int, Float> = [];
	public var autoBlink:Bool = true;
	/** Seconds that it takes to go from an animation to another **/
	public var blendTime:Float = DEFAULT_BLEND_TIME;
	public static inline final DEFAULT_BLEND_TIME:Float = 0.07;

	/** Used by the Character Editor: a bone that keeps moving (or -1), and the only blendshapes that should be on (or null) **/
	public var wiggleBone:Int = -1;
	public var previewShapes:Array<Int> = null;
	var wiggleTime:Float = 0;
	/** Used by the 3D Character Editor: stays on this moment of the animation, even if it's one that follows the music **/
	public var previewTime:Null<Float> = null;
	/** Shows what's on the left side of the body on the right one **/
	public var mirrored(default, null):Bool = false;
	/** Shows the animation without its edit **/
	public var ignoreEdit:Bool = false;

	var files:Array<Model3D> = [];
	public var current(default, null):AnimationSource;
	var blend:Float = 1;
	var lastRotations:Array<Quat>;
	var lastPositions:Array<Vec>;
	/** Current weight of each blendshape **/
	public var morphs(default, null):Array<Float>;
	var targets:Array<Float>;
	var pool:MathPool = new MathPool();
	var blinkTimer:Float = 2;
	var mouthTimer:Float = 0;

	/** Call it during the entire note, the mouth closes a moment later **/
	public function keepMouthOpen()
		mouthTimer = 0.25;

	public function new(model:Model3D, view:ModelView, ?bones:Map<String, String>, ?faceShapes:Map<String, String>)
	{
		this.model = model;
		this.view = view;
		rig = new Rig3D(model.nodes, model.parents, model.positions, bones);
		face = new Face3D(model.morphs, faceShapes);
		morphs = model.morphDefaults.copy();
		targets = model.morphDefaults.copy();
		lastRotations = [for (_ in model.nodes) new Quat()];
		lastPositions = [for (_ in model.nodes) new Vec()];
	}

	/**
	 * Finds an animation. It can be the name of a clip inside of the model, a pose from the animation set,
	 * or a clip from another file, if `file` is used. Without a name it uses the first clip of the file.
	 */
	public function find(name:String, ?file:String):AnimationSource
	{
		if (file != null)
		{
			var other:Model3D = Model3D.get(file, true);
			if (other == null) return null;
			files.push(other);
			if (other.clips.length < 1)
			{
				trace('"$file" has no animations!');
				return null;
			}
			var clip:Int = name != null && name.length > 0 ? clipIndex(other, name) : longestClip(other);
			if (clip < 0) return null;
			var source:AnimationSource = clipSource(other, clip);
			source.rig = new Rig3D(other.nodes, other.parents, other.positions);
			if (!source.rig.isHumanoid || !rig.isHumanoid) trace('"$file" can only be used if both skeletons are humanoids!');
			return source;
		}

		var clip:Int = clipIndex(model, name);
		if (clip >= 0) return clipSource(model, clip);

		var pose:PoseAnimation = set != null ? set.get(name) : null;
		if (set != null && set.file != null && (pose == null || !pose.hasPose))
		{
			var source:AnimationSource = findInSet(name);
			if (source != null)
			{
				source.pose = pose;
				source.mirrorsPlayer = set.mirrorsPlayer;
				return source;
			}
		}
		if (pose != null) return {length: pose.length, pose: pose, mirrorsPlayer: set.mirrorsPlayer};
		return name == STANDING ? {length: 1, pose: standing()} : null;
	}

	/** An animation that does nothing, to make new ones from zero **/
	public static inline final STANDING:String = 'standing';

	static function standing():PoseAnimation
		return {name: STANDING, length: 1, loop: false, bounce: 0, beats: 0, pop: 0, base: new Pose3D(), hasPose: true, keys: [{time: 0.0, pose: new Pose3D()}]};

	/** Uses an animation without changing the set of the model **/
	public function findInOtherSet(name:String, clip:String):AnimationSource
	{
		var lastSet:AnimationSet3D = set;
		var lastSource:AnimationSource = setSource;
		set = AnimationSet3D.open(name);
		setSource = null;
		var found:AnimationSource = find(clip);
		set = lastSet;
		setSource = lastSource;
		return found;
	}

	var setSource:AnimationSource = null;

	/** The names of the animations on the FBX of the set **/
	public function setClips():Array<String>
	{
		if (set == null || set.file == null) return [];
		if (setSource == null)
		{
			var file:Model3D = Model3D.get(set.file, true);
			if (file == null || file.clips.length < 1)
			{
				trace('"${set.file}" has no animations!');
				if (file != null) file.release();
				@:privateAccess set.file = null;
				return [];
			}
			files.push(file);
			setSource = clipSource(file, 0);
			setSource.rig = new Rig3D(file.nodes, file.parents, file.positions);
		}
		return [for (clip in setSource.file.clips) clip.substr(clip.lastIndexOf('|') + 1)];
	}

	function findInSet(name:String):AnimationSource
	{
		var clip:Int = setClips().indexOf(name);
		if (clip < 0) return null;
		var file:Model3D = setSource.file;
		return {length: NativeModel.clipLength(file.id, clip), clip: clip, file: file, rig: setSource.rig, nodes: setSource.nodes, morphs: setSource.morphs};
	}

	static function clipIndex(file:Model3D, name:String):Int
	{
		var clip:Int = file.clips.indexOf(name);
		if (clip < 0) // Blender exports them as "Armature|Name"
			for (i => other in file.clips)
				if (other.substr(other.lastIndexOf('|') + 1) == name) return i;
		return clip;
	}

	static function longestClip(file:Model3D):Int
	{
		var best:Int = 0;
		for (i in 0...file.clips.length)
			if (NativeModel.clipLength(file.id, i) > NativeModel.clipLength(file.id, best)) best = i;
		return best;
	}

	static function clipSource(file:Model3D, clip:Int):AnimationSource
		return {
			length: NativeModel.clipLength(file.id, clip),
			clip: clip,
			file: file,
			nodes: Bytes.alloc((file.nodes.length + 1) * 28),
			morphs: Bytes.alloc((NativeModel.clipMorphs(file.id, clip) + 1) * 4)
		};

	/** Call this when an animation starts, even if it's the same one **/
	public function start(source:AnimationSource, mirrored:Bool = false)
	{
		var turned:Bool = this.mirrored != mirrored;
		this.mirrored = mirrored;
		if (current == source && !turned && isOnBeat(source)) return; // It never stops, so there's no need to start it again
		if (current != null)
		{
			for (i in 0...lastRotations.length)
			{
				lastRotations[i].copyFrom(rig.physics.rotations[i]);
				lastPositions[i].copyFrom(rig.physics.positions[i]);
			}
			blend = 0;
		}
		current = source;
	}

	static inline function isOnBeat(source:AnimationSource):Bool
		return source.pose != null && source.pose.beats > 0;

	public function update(time:Float, beat:Float, elapsed:Float)
	{
		if (current == null) return;

		mouthTimer -= elapsed;
		pool.begin();
		move(time, beat, elapsed);
		MathPool.end();
	}

	function resetTargets()
	{
		for (i in 0...targets.length) targets[i] = model.morphDefaults[i];
	}

	function move(time:Float, beat:Float, elapsed:Float)
	{
		var onBeat:Bool = isOnBeat(current);
		if (previewTime != null)
		{
			time = previewTime;
			if (onBeat) beat = time / current.length * current.pose.beats;
		}
		else if (onBeat)
		{
			var loops:Float = beat / current.pose.beats;
			time = (loops - Math.floor(loops)) * current.length;
		}
		var eyesBusy:Bool = sample(time, beat, true);
		finish(eyesBusy, elapsed);
	}

	/** Weight of every blendshape during the current animation: `[blendshape][moment]` **/
	public function faceCurves(moments:Int):Array<Array<Float>>
	{
		var curves:Array<Array<Float>> = [for (_ in targets) []];
		if (current == null) return curves;
		for (i in 0...moments)
		{
			sample(current.length * i / Math.max(1, moments - 1), 0, false);
			for (id => value in fixedMorphs) targets[id] = value;
			for (id => curve in curves) curve.push(targets[id]);
		}
		return curves;
	}

	/** Moves the bones to a moment of the current animation, without physics or transitions. It isn't shown until the next update. **/
	public function pose(time:Float, beat:Float)
	{
		if (current == null) return;
		if (isOnBeat(current)) beat = time / current.length * current.pose.beats;
		sample(time, beat, true);
	}

	/** Returns if the eyes are doing something, and shouldn't blink **/
	function sample(time:Float, beat:Float, moveBones:Bool):Bool
	{
		resetTargets();
		var eyesBusy:Bool = false;
		var edit:PoseEdit3D = ignoreEdit ? null : current.edit;
		if (current.clip != null)
		{
			if (moveBones) applyClip(time, beat);
			if (current.rig == null) applyClipFace(time);
		}
		if (current.pose != null)
		{
			var pose:Pose3D = AnimationSet3D.sample(current.pose, time, beat);
			if (current.clip == null && moveBones) rig.applyPose(pose, beat);

			// The mouth closes a bit if the note isn't being held
			var mouth:Float = time < 0.32 || mouthTimer > 0 || isOnBeat(current) ? 1 : 1 - 0.7 * Math.min(1, (time - 0.32) / 0.2);
			for (name => weight in pose.face)
			{
				if (mirrored) name = name == 'winkL' ? 'winkR' : name == 'winkR' ? 'winkL' : name;
				if ((name == 'blink' || name == 'winkL' || name == 'winkR' || name == 'happy') && weight > 0.4) eyesBusy = true;
				for (id in face.get(name)) targets[id] += Face3D.isMouth(name) ? weight * mouth : weight;
			}
		}
		if (edit != null)
		{
			if (moveBones) edit.applyBones(rig, time);
			edit.applyFace(targets, time);
			if (edit.usesBlink) eyesBusy = true;
		}
		if (mirrored && moveBones) rig.mirror();
		return eyesBusy;
	}

	function finish(eyesBusy:Bool, elapsed:Float)
	{
		if (blend < 1)
		{
			blend = blendTime > 0 ? Math.min(1, blend + elapsed / blendTime) : 1;
			for (i in 0...rig.rotations.length)
			{
				rig.rotations[i] = Quat.lerp(lastRotations[i], rig.rotations[i], blend);
				var from:Vec = lastPositions[i];
				rig.positions[i] = from.add(rig.positions[i].sub(from).scale(blend));
			}
		}
		rig.physics.update(elapsed);
		if (wiggleBone >= 0)
		{
			wiggleTime += elapsed;
			rig.wiggle(wiggleBone, wiggleTime);
		}

		if (autoBlink)
		{
			blinkTimer -= elapsed;
			if (blinkTimer < 0.14 && !eyesBusy)
				for (id in face.get('blink')) targets[id] = Math.sin(Math.max(0, blinkTimer) / 0.14 * Math.PI);
			if (blinkTimer <= 0) blinkTimer = 1.5 + Math.random() * 3.5;
		}
		if (previewShapes != null)
		{
			resetTargets();
			for (id in previewShapes) targets[id] = 1;
		}
		for (id => value in fixedMorphs) targets[id] = value;

		var speed:Float = Math.min(1, elapsed * 28);
		for (i in 0...morphs.length)
		{
			morphs[i] += (targets[i] - morphs[i]) * speed;
			view.morphData.setFloat(i * 4, morphs[i]);
		}
		for (i in 0...rig.rotations.length) view.setNode(i, rig.rotations[i], rig.positions[i]);
	}

	function applyClip(time:Float, beat:Float)
	{
		var file:Model3D = current.file;
		var target:Rig3D = current.rig != null ? current.rig : rig;
		NativeModel.sampleNodes(file.id, current.clip, time, current.nodes);
		var data:Bytes = current.nodes;
		for (i in 0...file.nodes.length)
		{
			var at:Int = i * 28;
			target.rotations[i] = new Quat(data.getFloat(at), data.getFloat(at + 4), data.getFloat(at + 8), data.getFloat(at + 12));
			target.positions[i] = new Vec(data.getFloat(at + 16), data.getFloat(at + 20), data.getFloat(at + 24));
		}
		if (current.rig != null) rig.applyRetargeted(current.rig, beat, current.pose != null ? current.pose.bounce : 0);
	}

	function applyClipFace(time:Float)
	{
		var file:Model3D = current.file;
		NativeModel.sampleMorphs(file.id, current.clip, time, current.morphs);
		for (i in 0...NativeModel.clipMorphs(file.id, current.clip)) targets[NativeModel.clipMorphId(file.id, current.clip, i)] = current.morphs.getFloat(i * 4);
	}

	public function dispose()
	{
		for (file in files) file.release();
		files = [];
		current = null;
		view.dispose();
	}
}
#end
